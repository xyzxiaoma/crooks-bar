class_name GuideOverlay
extends Control

## Paginated Single-Card Flip-Through Rule Deck (`酒馆法则`) for Crook's Bar.
## Minimalist 1920s noir tabletop composition — zero clunky baroque frames!
## - One large, atmospheric centered Rule Card flipped one at a time (1 / 4 .. 4 / 4)
## - Subtle angled peeking deck silhouettes stacked behind the active card for tactile depth
## - Smooth slide + fade + gentle tilt Tween via A / D, Left / Right, mouse wheel, or prev/next buttons
## - Richer backdrop dim (0.86) so Pause menu never ghosts behind it
## - Custom vector Art-Deco progress dots & etched glyphs (zero system emojis / ASCII hacks!)

signal close_requested
signal ui_sfx(key: String)

const PAGE_COUNT := 4
const CARD_W := 492.0
const CARD_H := 424.0
const STAGE_W := 564.0
const STAGE_H := 446.0

var _deck_root: VBoxContainer
var _stage: Control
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

## Minimal custom vector emblem for Card I (Bid / Merchant) & Card II (Pass / Drop)
class _RuleEmblem extends Control:
	var kind := "BID"
	var accent := CrooksTheme.BRASS_GOLD:
		set(v):
			accent = v
			queue_redraw()

	func _init(p_kind := "BID", p_accent := CrooksTheme.BRASS_GOLD) -> void:
		kind = p_kind
		accent = p_accent
		custom_minimum_size = Vector2(78, 78)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var hi := CrooksTheme.BRASS_HOT
		var dim := Color(accent.r, accent.g, accent.b, 0.34)
		draw_circle(c, r, Color(0.06, 0.04, 0.03, 0.90))
		draw_arc(c, r, 0.0, TAU, 44, Color(accent.r, accent.g, accent.b, 0.72), 1.6, true)
		draw_arc(c, r * 0.84, 0.0, TAU, 36, dim, 1.0, true)

		if kind == "BID":
			# Etched mystery box + peek eye / price rays
			var bx := Rect2(c + Vector2(-r * 0.44, -r * 0.14), Vector2(r * 0.88, r * 0.52))
			draw_rect(bx, Color(0.14, 0.09, 0.06, 0.96), true)
			draw_rect(bx, accent, false, 1.8)
			draw_line(bx.position + Vector2(-3, -4), bx.position + Vector2(bx.size.x + 3, -10), hi, 2.2, true)
			var gc := c + Vector2(0, -r * 0.44)
			draw_line(gc + Vector2(0, -7), gc + Vector2(0, 4), hi, 1.6, true)
			draw_line(gc + Vector2(-10, -3), gc + Vector2(-4, 3), accent, 1.4, true)
			draw_line(gc + Vector2(10, -3), gc + Vector2(4, 3), accent, 1.4, true)
		else:
			# Opposing decision arrows (Buy green right vs Pass brass left -$50)
			var top_y := c.y - r * 0.22
			var bot_y := c.y + r * 0.24
			draw_line(Vector2(c.x - r * 0.44, top_y), Vector2(c.x + r * 0.38, top_y), CrooksTheme.FELT_SAFE, 2.4, true)
			draw_line(Vector2(c.x + r * 0.16, top_y - 8), Vector2(c.x + r * 0.40, top_y), CrooksTheme.FELT_SAFE, 2.4, true)
			draw_line(Vector2(c.x + r * 0.16, top_y + 8), Vector2(c.x + r * 0.40, top_y), CrooksTheme.FELT_SAFE, 2.4, true)
			draw_line(Vector2(c.x + r * 0.44, bot_y), Vector2(c.x - r * 0.38, bot_y), accent, 2.4, true)
			draw_line(Vector2(c.x - r * 0.16, bot_y - 8), Vector2(c.x - r * 0.40, bot_y), accent, 2.4, true)
			draw_line(Vector2(c.x - r * 0.16, bot_y + 8), Vector2(c.x - r * 0.40, bot_y), accent, 2.4, true)

## Custom vector Art-Deco progress dot (zero Unicode circle hacks!)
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
		add_theme_stylebox_override("normal", empty)
		add_theme_stylebox_override("hover", empty)
		add_theme_stylebox_override("pressed", empty)
		add_theme_stylebox_override("focus", empty)

	func _draw() -> void:
		var c := size * 0.5
		if active:
			draw_circle(c, 7.5, Color(accent.r, accent.g, accent.b, 0.24))
			draw_circle(c, 4.8, CrooksTheme.BRASS_HOT)
			draw_arc(c, 6.2, 0.0, TAU, 24, accent, 1.3, true)
		else:
			draw_arc(c, 4.4, 0.0, TAU, 20, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.72), 1.3, true)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	# Rich smoky tabletop backdrop (0.90 alpha so nothing ever ghosts behind the single rule card)
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.90)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(_on_scrim_gui_input)
	add_child(scrim)

	# Soft extra center velvet darkening for clean focal separation
	var center_veil := CrooksTheme.make_velvet_radial_scrim(CrooksTheme.INK_DEEP, 0.52)
	center_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_veil)

	# Quiet top-right dismiss button so player can always exit on any page
	_close_top_btn = CrooksTheme.make_noir_button("关闭", 13, Vector2(118, 34), CrooksTheme.BRASS_DIM, "ESC")
	_close_top_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_close_top_btn.offset_left = -146
	_close_top_btn.offset_right = -28
	_close_top_btn.offset_top = 20
	_close_top_btn.offset_bottom = 54
	_close_top_btn.pressed.connect(func() -> void: close_requested.emit())
	add_child(_close_top_btn)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_deck_root = VBoxContainer.new()
	_deck_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_deck_root.add_theme_constant_override("separation", 14)
	_deck_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_deck_root)

	# Minimalist Header
	var head := VBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 4)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_root.add_child(head)

	var title_lbl := CrooksTheme.make_label("酒馆法则", 28, CrooksTheme.BRASS_HOT, false, true)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title_lbl)

	_page_counter_lbl = CrooksTheme.make_label("RULES OF THE TABLE  ·  1 / 4  ·  A / D 或滚轮翻页", 11, CrooksTheme.BRASS_GOLD, true, true)
	_page_counter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_page_counter_lbl)

	var top_rule := CrooksTheme.ArtDecoDivider.new(340.0, CrooksTheme.BRASS_GOLD, false, false)
	top_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	head.add_child(top_rule)

	# Stacked Card Deck Stage (subtle peeking angled silhouettes behind active card)
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(STAGE_W, STAGE_H)
	_stage.size = Vector2(STAGE_W, STAGE_H)
	_stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage.gui_input.connect(_on_scrim_gui_input)
	_deck_root.add_child(_stage)

	_build_stacked_deck_silhouettes()

	var card_specs := [
		{"roman": "I / IV", "title": "坐庄叫价", "accent": CrooksTheme.BRASS_GOLD, "body": _build_card_bid_body()},
		{"roman": "II / IV", "title": "接盘或跳过", "accent": CrooksTheme.BRASS_HOT, "body": _build_card_pass_body()},
		{"roman": "III / IV", "title": "四种黑箱", "accent": CrooksTheme.BLOOD_DANGER, "body": _build_card_boxes_body()},
		{"roman": "IV / IV", "title": "千术、房租与互动", "accent": CrooksTheme.FELT_SAFE, "body": _build_card_cheats_body()},
	]
	_page_cards.clear()
	for i in range(card_specs.size()):
		var sp: Dictionary = card_specs[i]
		var card := _build_single_rule_card(i, sp["roman"], sp["title"], sp["accent"], sp["body"])
		_stage.add_child(card)
		_page_cards.append(card)

	# Navigation + Progress Dots Footer
	var nav_row := HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 22)
	nav_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_root.add_child(nav_row)

	_prev_btn = _make_nav_button("上一张", -1, Vector2(158, 42), CrooksTheme.BRASS_GOLD, "A")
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

	_next_btn = _make_nav_button("下一张", 1, Vector2(220, 42), CrooksTheme.BRASS_HOT, "D")
	_next_btn.pressed.connect(_on_next_or_finish_pressed)
	nav_row.add_child(_next_btn)

	_wire_focus()
	go_to_page(0, false)

func _build_stacked_deck_silhouettes() -> void:
	_back_cards.clear()
	var base_pos := _card_center_pos()
	var configs := [
		{"offset": Vector2(-18.0, 9.0), "rot": -3.2, "alpha": 0.42},
		{"offset": Vector2(18.0, 6.0), "rot": 2.8, "alpha": 0.56},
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
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.068, 0.046, 0.032, 0.94)
		sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.52)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.65)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
		back.add_theme_stylebox_override("panel", sb)
		back.set_meta("_rest_pos", back.position)
		back.set_meta("_rest_rot", float(cfg["rot"]))
		_stage.add_child(back)
		_back_cards.append(back)

func _card_center_pos() -> Vector2:
	return Vector2((STAGE_W - CARD_W) * 0.5, (STAGE_H - CARD_H) * 0.5)

func _make_nav_button(label_text: String, dir: int, min_size: Vector2, accent: Color, key_hint: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", accent, 14.0, 8.0))
	b.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent, 14.0, 8.0))
	b.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent, 14.0, 8.0))
	b.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent, 14.0, 8.0))
	b.add_theme_stylebox_override("disabled", CrooksTheme.make_noir_button_style("disabled", accent, 14.0, 8.0))

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)

	var chev: CrooksTheme.BrassChevron = null
	if dir < 0:
		chev = CrooksTheme.BrassChevron.new(-1, accent, Vector2(14, 16))
		chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chev)

	var lbl := CrooksTheme.make_label(label_text, 15, CrooksTheme.PARCHMENT, false, true)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var k_pill := PanelContainer.new()
	k_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.72)
	ksb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	ksb.set_border_width_all(1)
	ksb.set_corner_radius_all(3)
	ksb.content_margin_left = 6.0
	ksb.content_margin_right = 6.0
	ksb.content_margin_top = 1.0
	ksb.content_margin_bottom = 1.0
	k_pill.add_theme_stylebox_override("panel", ksb)
	var kl := CrooksTheme.make_label(key_hint, 11, CrooksTheme.BRASS_GOLD, true, true)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	k_pill.add_child(kl)
	row.add_child(k_pill)

	if dir > 0:
		chev = CrooksTheme.BrassChevron.new(1, accent, Vector2(14, 16))
		chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chev)

	b.set_meta("_nav_lbl", lbl)
	b.set_meta("_nav_key_lbl", kl)
	b.set_meta("_nav_chev", chev)
	return b

func _build_single_rule_card(idx: int, step_badge: String, title_txt: String, accent: Color, body: Control) -> PanelContainer:
	var card := PanelContainer.new()
	card.position = _card_center_pos()
	card.size = Vector2(CARD_W, CARD_H)
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.pivot_offset = Vector2(CARD_W * 0.5, CARD_H * 0.5)
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", CrooksTheme.make_tarot_card_style(accent, true))
	card.set_meta("_accent", accent)
	card.set_meta("_idx", idx)
	card.visible = (idx == 0)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	# Step Badge Row: ◆ I / IV ◆
	var num_row := HBoxContainer.new()
	num_row.alignment = BoxContainer.ALIGNMENT_CENTER
	num_row.add_theme_constant_override("separation", 10)
	num_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d_l := CrooksTheme.ArtDecoDiamond.new(accent, Vector2(8, 8))
	d_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var step_pill := PanelContainer.new()
	step_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	step_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(accent))
	var num_lbl := CrooksTheme.make_label(step_badge, 13, CrooksTheme.BRASS_HOT, true, true)
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	step_pill.add_child(num_lbl)
	var d_r := CrooksTheme.ArtDecoDiamond.new(accent, Vector2(8, 8))
	d_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	num_row.add_child(d_l)
	num_row.add_child(step_pill)
	num_row.add_child(d_r)
	vbox.add_child(num_row)

	var t_lbl := CrooksTheme.make_label(title_txt, 25, CrooksTheme.BRASS_HOT, false, true)
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(t_lbl)

	var hr := CrooksTheme.make_fading_rule(accent, CARD_W - 64.0, 1.0, true, true, 0.62)
	hr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(hr)

	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(body)

	var bot_hr := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, CARD_W - 110.0, 1.0, true, true, 0.40)
	bot_hr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(bot_hr)

	return card

func _make_bbcode_block(bbcode: String, font_size := 15, col: Color = CrooksTheme.PARCHMENT, min_w := 432.0, min_h := 48.0) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = false
	r.selection_enabled = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size = Vector2(min_w, min_h)
	r.size = Vector2(min_w, min_h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_override("normal_font", CrooksTheme.zh_regular())
	r.add_theme_font_override("bold_font", CrooksTheme.zh_bold())
	r.add_theme_font_size_override("normal_font_size", font_size)
	r.add_theme_color_override("default_color", col)
	r.add_theme_color_override("font_shadow_color", Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88))
	r.add_theme_constant_override("shadow_offset_x", 1)
	r.add_theme_constant_override("shadow_offset_y", 1)
	r.text = bbcode
	return r

func _build_card_bid_body() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var emb := _RuleEmblem.new("BID", CrooksTheme.BRASS_GOLD)
	emb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(emb)

	v.add_child(_make_bbcode_block(
		"[center]每轮掌柜先暗看黑箱真伪，用 [color=#FCE29B]A / D[/color] 定价并按 [color=#FCE29B]E[/color] 推给下家[/center]",
		16,
		CrooksTheme.PARCHMENT,
		432.0,
		52.0
	))

	v.add_child(_make_bbcode_block(
		"[center][color=#FCE29B]纯金抬高价[/color] 赚满差价   ·   [color=#D93D34]炸弹压低价[/color] 诱人接盘\n持有 [color=#D93D34]掉包计 [F][/color] 时，坐庄也可暗把箱子换成炸弹[/center]",
		14,
		CrooksTheme.ASH_MUTED,
		432.0,
		54.0
	))
	return v

func _build_card_pass_body() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var emb := _RuleEmblem.new("PASS", CrooksTheme.BRASS_HOT)
	emb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(emb)

	v.add_child(_make_bbcode_block(
		"[center]买家按 [color=#46B87A]E[/color] 买下开箱，或按 [color=#FCE29B]Q[/color] 跳过并降价 [color=#FCE29B]$50[/color] 甩给下家[/center]",
		16,
		CrooksTheme.PARCHMENT,
		432.0,
		52.0
	))

	v.add_child(_make_bbcode_block(
		"[center][color=#D93D34]若全员跳过流拍，黑箱退回掌柜——必须亲自开箱！[/color]\n买家也可发动 [color=#D93D34]掉包计[/color]，暗换炸弹后顺势甩给下家[/center]",
		14,
		CrooksTheme.ASH_MUTED,
		432.0,
		54.0
	))
	return v

func _build_card_boxes_body() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var specs := [
		{"id": "GOLD", "col": CrooksTheme.BRASS_HOT, "bb": "[color=#FCE29B]纯金筹码[/color]   立刻入账 [color=#FCE29B]+$900 / +$1,200[/color]"},
		{"id": "BOMB", "col": CrooksTheme.BLOOD_DANGER, "bb": "[color=#D93D34]定时炸弹[/color]   强制举起左轮扣动扳机"},
		{"id": "SNIPE", "col": CrooksTheme.BLOOD_DANGER, "bb": "[color=#D93D34]借刀杀人[/color]   指定任一对手立刻开枪"},
		{"id": "ROBIN_HOOD", "col": CrooksTheme.FELT_SAFE, "bb": "[color=#46B87A]劫富济贫[/color]   与全场首富互换全部筹码"},
	]
	for sp in specs:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.custom_minimum_size = Vector2(420.0, 44.0)
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var g := GuideGlyphControl.new(sp["id"], sp["col"])
		g.custom_minimum_size = Vector2(38, 38)
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(g)

		var line := _make_bbcode_block(sp["bb"], 15, CrooksTheme.PARCHMENT, 344.0, 32.0)
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(line)
		v.add_child(row)
	return v

func _build_card_cheats_body() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var thumbs := HBoxContainer.new()
	thumbs.alignment = BoxContainer.ALIGNMENT_CENTER
	thumbs.add_theme_constant_override("separation", 34)
	thumbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [
		{"tex": CrooksTheme.TEX_CARD_PEEK, "col": CrooksTheme.BRASS_HOT, "bb": "[center][color=#FCE29B]偷窥镜 [F][/color]\n[color=#A99B84]私密验盒 仅自己可见[/color][/center]"},
		{"tex": CrooksTheme.TEX_CARD_SWAP, "col": CrooksTheme.BLOOD_DANGER, "bb": "[center][color=#D93D34]掉包计 [F / G][/color]\n[color=#A99B84]暗换定时炸弹 设局坑人[/color][/center]"},
	]:
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 6)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(62, 84)
		frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = CrooksTheme.INK_DEEP
		fsb.border_color = spec["col"]
		fsb.set_border_width_all(1)
		fsb.set_corner_radius_all(3)
		fsb.set_content_margin_all(2)
		frame.add_theme_stylebox_override("panel", fsb)

		var art := TextureRect.new()
		art.texture = CrooksTheme.load_tex(spec["tex"])
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(art)
		col.add_child(frame)

		var cap := _make_bbcode_block(spec["bb"], 13, CrooksTheme.PARCHMENT, 168.0, 44.0)
		cap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cap.add_theme_constant_override("line_separation", -1)
		col.add_child(cap)
		thumbs.add_child(col)
	v.add_child(thumbs)

	var mid_hr := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 360.0, 1.0, true, true, 0.45)
	mid_hr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(mid_hr)

	v.add_child(_make_bbcode_block(
		"[center]每夜补发 [color=#FCE29B]1 张千术牌[/color] · 每 [color=#FCE29B]3 轮[/color] 收租，[color=#D93D34]缺钱立刻开枪！[/color]\n[color=#A99B84]桌边互动 [1]-[5] 喝酒/抽烟/拍桌/狂笑/抛筹码 · 语音 [V] 说话 [M] 静音[/color][/center]",
		13,
		CrooksTheme.PARCHMENT,
		436.0,
		56.0
	))
	return v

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

## Compatible with existing main.gd A/D & Left/Right navigation calls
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
		in_card.rotation_degrees = float(dir) * 3.8
		in_card.modulate.a = 0.0

		_flip_tw = create_tween().set_parallel(true)
		_flip_tw.tween_property(out_card, "position:x", center_pos.x - float(dir) * 68.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_flip_tw.tween_property(out_card, "rotation_degrees", -float(dir) * 3.5, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_flip_tw.tween_property(out_card, "modulate:a", 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

		_flip_tw.tween_property(in_card, "position", center_pos, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_flip_tw.tween_property(in_card, "rotation_degrees", 0.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_flip_tw.tween_property(in_card, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

		# Tactile stacked deck jostle behind active card
		for bi in range(_back_cards.size()):
			var bc := _back_cards[bi]
			var rp: Vector2 = bc.get_meta("_rest_pos")
			var rr: float = float(bc.get_meta("_rest_rot"))
			var kick := -float(dir) * (5.0 if bi == 0 else 8.0)
			bc.position = rp + Vector2(kick, 0.0)
			bc.rotation_degrees = rr - float(dir) * 1.1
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
	for i in range(_page_dots.size()):
		var d := _page_dots[i] as _PageDot
		d.active = (i == _current_page)
		d.accent = cur_accent

	_prev_btn.disabled = (_current_page <= 0)
	_prev_btn.modulate.a = 0.42 if _prev_btn.disabled else 1.0

	var is_last := (_current_page >= PAGE_COUNT - 1)
	var next_lbl: Label = _next_btn.get_meta("_nav_lbl")
	var next_key: Label = _next_btn.get_meta("_nav_key_lbl")
	var next_chev: Control = _next_btn.get_meta("_nav_chev")
	if is_last:
		next_lbl.text = "我明白了"
		next_key.text = "SPACE / ESC"
		if next_chev != null:
			next_chev.visible = false
		_next_btn.custom_minimum_size = Vector2(236, 42)
		_next_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.FELT_SAFE, 14.0, 8.0))
		_next_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.FELT_SAFE, 14.0, 8.0))
		_next_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.FELT_SAFE, 14.0, 8.0))
	else:
		next_lbl.text = "下一张"
		next_key.text = "D"
		if next_chev != null:
			next_chev.visible = true
		_next_btn.custom_minimum_size = Vector2(182, 42)
		_next_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_HOT, 14.0, 8.0))
		_next_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.BRASS_HOT, 14.0, 8.0))
		_next_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BRASS_HOT, 14.0, 8.0))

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
