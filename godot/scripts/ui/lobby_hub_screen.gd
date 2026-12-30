class_name LobbyHubScreen
extends Control

## Online Tavern Lounge (`联机酒馆广场`) for Crook's Bar — Style C (Stylized Dark-Comedy Speakeasy Poker UI).
## - ZERO raw IP/Port exposed in main UI (tucked-away LAN fallback link at bottom-right).
## - Deep burgundy velvet & rich dark charcoal riveted poker cards (`make_poker_velvet_style` + `attach_poker_frame`).
## - Docked chunky raised gold/charcoal folder filter tabs over the Public Tables poker ledger.
## - Live「牌局契约」Preview Plaque in Host Table card eliminates the 300px dead void at 900p/1080p,
##   and automatically collapses on viewports < 780px height (720p guard) for 0 off-screen failures!

signal back_requested
signal refresh_rooms_requested(filters: Dictionary)
signal create_room_requested(opts: Dictionary)
signal join_by_code_requested(code: String, password: String)
signal lan_fallback_requested
signal logout_requested
signal ui_sfx(key: String)

const PRESET_LABELS := {
	"standard": "标准酒馆",
	"blitz": "极速收租",
	"chaos": "疯狂老千",
}

const PRESET_CONTRACTS := {
	"standard": {
		"tagline": "经典黑箱博弈 · 稳健算计",
		"chips": "初始 $1,000",
		"rent": "基准房租 $1,000",
		"rounds": "3 轮 / 夜",
		"timeout": "60s 限时",
	},
	"blitz": {
		"tagline": "高压极速收租 · 寸秒必争",
		"chips": "初始 $800",
		"rent": "基准房租 $800",
		"rounds": "2 轮 / 夜",
		"timeout": "30s 限时",
	},
	"chaos": {
		"tagline": "高额豪赌牌局 · 老千翻盘",
		"chips": "初始 $1,500",
		"rent": "基准房租 $1,200",
		"rounds": "3 轮 / 夜",
		"timeout": "60s 限时",
	},
}

const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

## Custom-drawn brass padlock icon for password-protected rooms (zero emojis!)
class _LockGlyph extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD
		draw_arc(Vector2(c.x, c.y - 2.4), 3.9, PI, TAU, 16, Color(0.06, 0.03, 0.03), 3.2, true)
		draw_arc(Vector2(c.x, c.y - 2.4), 3.9, PI, TAU, 16, col, 1.6, true)
		var body := Rect2(Vector2(c.x - 5.2, c.y - 1.5), Vector2(10.4, 8.2))
		draw_rect(body, Color(0.26, 0.09, 0.12, 0.95), true)
		draw_rect(body, col, false, 1.6)
		draw_circle(Vector2(c.x, c.y + 2.4), 1.5, CrooksTheme.BRASS_HOT)

## Custom-drawn 4-seat poker-chip occupancy strip (zero ASCII circles!)
class _SeatDotsGlyph extends Control:
	var occupied := 1:
		set(v):
			occupied = clampi(v, 0, 4)
			queue_redraw()
	var capacity := 4

	func _init(p_occ := 1, p_cap := 4) -> void:
		occupied = clampi(p_occ, 0, p_cap)
		capacity = maxi(1, p_cap)
		custom_minimum_size = Vector2(54, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := 5.0
		var spacing := 13.0
		var start_x := (size.x - spacing * float(capacity - 1)) * 0.5
		var cy := size.y * 0.5
		for i in range(capacity):
			var p := Vector2(start_x + float(i) * spacing, cy)
			if i < occupied:
				# Gleaming crimson-and-gold miniature poker chip with dark ink rim
				draw_circle(p + Vector2(0.0, 1.2), r + 0.6, Color(0.04, 0.02, 0.02, 0.85))
				draw_circle(p, r, CrooksTheme.BRASS_GOLD)
				draw_arc(p, r, 0.0, TAU, 18, Color(0.06, 0.03, 0.03), 1.4, true)
				draw_circle(p, r * 0.54, Color(0.62, 0.14, 0.17, 1.0))
				draw_circle(p, r * 0.24, CrooksTheme.BRASS_HOT)
			else:
				# Recessed dark charcoal empty chip socket
				draw_circle(p, r - 0.3, Color(0.07, 0.05, 0.055, 0.90))
				draw_arc(p, r - 0.3, 0.0, TAU, 16, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55), 1.3, true)

## Small live emerald beacon dot for footer stats
class _LiveStatDot extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 4.4, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.30))
		draw_circle(c, 2.8, CrooksTheme.FELT_SAFE)
		draw_arc(c, 2.8, 0.0, TAU, 14, Color(0.05, 0.03, 0.03, 0.85), 1.0, true)

var _root_margin: MarginContainer
var _root_vbox: VBoxContainer
var _back_btn: Button
var _account_badge: AccountBadge

# Left column (Docked Tabs + Public Tables Poker Card)
var _filter_btns: Dictionary = {}  # id -> Button
var _active_filter := "all"        # "all" | "lobby" | "standard" | "blitz" | "chaos"
var _search_edit: LineEdit
var _refresh_btn: Button
var _rooms_list: VBoxContainer
var _empty_state: CenterContainer

# Right column Card 1 (Join by Code — Deep Burgundy Velvet)
var _right_col: VBoxContainer
var _join_card: PanelContainer
var _join_vbox: VBoxContainer
var _code_edit: LineEdit
var _paste_btn: Button
var _join_pwd_edit: LineEdit
var _join_code_btn: Button
var _updating_code_text := false

# Right column Card 2 (Create Table + Live Contract Preview Plaque)
var _create_card: PanelContainer
var _create_vbox: VBoxContainer
var _room_name_edit: LineEdit
var _vis_public_btn: Button
var _vis_private_btn: Button
var _create_pwd_edit: LineEdit
var _create_preset_btns: Dictionary = {}
var _contract_plaque: PanelContainer
var _contract_tagline_lbl: Label
var _contract_stat_lbls: Dictionary = {}
var _create_spacer: Control
var _create_cta_btn: Button

# Footer
var _stats_lbl: Label
var _feedback_lbl: Label
var _lan_link_btn: Button

# State
var _user: Dictionary = {}
var _create_is_public := true
var _create_preset := "standard"
var _busy := false
var _rooms: Array = []
var _room_name_user_edited := false
var _is_compact_720 := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	_set_filter("all", false)
	_set_create_visibility(true, false)
	_set_create_preset("standard", false)
	set_rooms([], {"online_users": 0, "active_rooms": 0})
	resized.connect(_update_responsive_contract)
	_update_responsive_contract()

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
	# 1. Warm dark speakeasy radial vignette over the wide 3D tavern table
	var scrim := TextureRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.065, 0.032, 0.028, 0.62),
		Color(0.055, 0.028, 0.024, 0.74),
		Color(0.042, 0.020, 0.018, 0.86),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.46)
	gtex.fill_to = Vector2(1.06, 0.5)
	gtex.width = 256
	gtex.height = 192
	scrim.texture = gtex
	add_child(scrim)

	# 2. Padded Full-Screen Root VBox
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 28)
	_root_margin.add_theme_constant_override("margin_right", 28)
	_root_margin.add_theme_constant_override("margin_top", 10)
	_root_margin.add_theme_constant_override("margin_bottom", 8)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 8)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(_root_vbox)

	_build_top_bar()
	_build_main_columns()
	_build_footer()

func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 44)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(bar)

	_back_btn = CrooksTheme.make_ghost_button("← 返回大厅", 14, Vector2(114, 36), CrooksTheme.PARCHMENT)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		back_requested.emit()
	)
	bar.add_child(_back_btn)

	var vsep := ColorRect.new()
	vsep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.36)
	vsep.custom_minimum_size = Vector2(2, 22)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(vsep)

	var title_group := HBoxContainer.new()
	title_group.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_group.add_theme_constant_override("separation", 12)
	title_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(title_group)

	var zh_lbl := _make_comic_title("联机酒馆广场", 25, Color(0.988, 0.878, 0.545), 4)
	zh_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_group.add_child(zh_lbl)

	var badge := CrooksTheme.make_gold_pill_badge("TAVERN LOUNGE", CRIMSON_BADGE, true)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_group.add_child(badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)

	_account_badge = AccountBadge.new()
	_account_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_account_badge.logout_requested.connect(func() -> void: logout_requested.emit())
	_account_badge.ui_sfx.connect(func(key: String) -> void: ui_sfx.emit(key))
	bar.add_child(_account_badge)

func _build_main_columns() -> void:
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 22)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(cols)

	# --- LEFT 60%: Docked Chunky Folder Tabs + Riveted Public Tables Poker Card ---
	var left_wrap := VBoxContainer.new()
	left_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_wrap.size_flags_stretch_ratio = 1.50
	left_wrap.add_theme_constant_override("separation", 0)
	left_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(left_wrap)

	# Docked chunky raised gold / recessed charcoal folder tabs directly atop the card!
	var tab_pad := MarginContainer.new()
	tab_pad.add_theme_constant_override("margin_left", 14)
	tab_pad.add_theme_constant_override("margin_right", 14)
	tab_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_wrap.add_child(tab_pad)

	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_pad.add_child(frow)

	var filter_defs := [
		["all", "全部"],
		["lobby", "等待中"],
		["standard", "标准"],
		["blitz", "极速"],
		["chaos", "疯狂"],
	]
	_filter_btns.clear()
	for pair in filter_defs:
		var fid: String = str(pair[0])
		var flbl: String = str(pair[1])
		var fb := CrooksTheme.make_underline_tab(flbl, fid == "all", 14)
		var cap_id: String = fid
		fb.pressed.connect(func() -> void:
			_set_filter(cap_id, true)
			_emit_refresh()
		)
		frow.add_child(fb)
		_filter_btns[fid] = fb

	# Main Public Tables Poker Card
	var ledger := PanelContainer.new()
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ledger.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(20.0, 16.0, false))
	CrooksTheme.attach_poker_frame(ledger, CrooksTheme.BRASS_GOLD)
	left_wrap.add_child(ledger)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ledger.add_child(lv)

	# Header Row inside card: Bold Title + Badge + Recessed Search + Chunky Refresh
	var l_head := HBoxContainer.new()
	l_head.alignment = BoxContainer.ALIGNMENT_CENTER
	l_head.add_theme_constant_override("separation", 10)
	l_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(l_head)

	var l_title := _make_comic_title("公开牌桌", 18, CrooksTheme.BRASS_HOT, 3)
	l_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_head.add_child(l_title)

	var l_badge := CrooksTheme.make_gold_pill_badge("PUBLIC TABLES", CrooksTheme.BRASS_GOLD, true)
	l_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l_head.add_child(l_badge)

	var head_sp := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l_head.add_child(head_sp)

	_search_edit = CrooksTheme.make_input_field("搜索房名 / 房主 / 房码", Vector2(192, 34), false, false)
	_compact_input_padding(_search_edit, 4.0)
	_search_edit.custom_minimum_size = Vector2(204, 34)
	_search_edit.text_submitted.connect(func(_t: String) -> void: _emit_refresh())
	l_head.add_child(_search_edit)

	_refresh_btn = CrooksTheme.make_ghost_button("刷新", 13, Vector2(68, 34), CrooksTheme.BRASS_GOLD)
	_refresh_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_emit_refresh()
	)
	l_head.add_child(_refresh_btn)

	var top_rule := ColorRect.new()
	top_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.28)
	top_rule.custom_minimum_size = Vector2(0, 2)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(top_rule)

	# Scrollable Public Room List + Rich Tavern Empty State
	var list_holder := Control.new()
	list_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(list_holder)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_holder.add_child(scroll)

	_rooms_list = VBoxContainer.new()
	_rooms_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_list.add_theme_constant_override("separation", 8)
	_rooms_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_rooms_list)

	_empty_state = CenterContainer.new()
	_empty_state.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_holder.add_child(_empty_state)

	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 10)
	ev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_state.add_child(ev)

	# Unstretched 64x64 tavern crest badge in empty state
	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var crest_img := TextureRect.new()
		crest_img.texture = crest_tex
		crest_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest_img.custom_minimum_size = Vector2(64, 64)
		crest_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crest_img.modulate = Color(1.0, 0.93, 0.80, 0.84)
		crest_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ev.add_child(crest_img)

	var e_div := CrooksTheme.ArtDecoDivider.new(180.0, CrooksTheme.BRASS_GOLD, false, false)
	e_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ev.add_child(e_div)

	var e_title := _make_comic_title("暂无公开牌桌", 20, CrooksTheme.BRASS_HOT, 3)
	e_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(e_title)

	var e_sub := CrooksTheme.make_label("酒馆正虚位以待 — 在右侧开设新牌桌，或输入朋友的 6 位房间码入座", 13, CrooksTheme.PARCHMENT, false, false)
	e_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(e_sub)

	# --- RIGHT 40%: 2 Stacked Poker Cards ---
	_right_col = VBoxContainer.new()
	_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_col.size_flags_stretch_ratio = 1.0
	_right_col.add_theme_constant_override("separation", 12)
	_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(_right_col)

	_build_join_code_card(_right_col)
	_build_create_table_card(_right_col)

func _compact_input_padding(le: LineEdit, pad_v := 4.0) -> void:
	for st in ["normal", "focus", "read_only"]:
		var existing := le.get_theme_stylebox(st)
		if existing != null:
			var dup := existing.duplicate() as StyleBox
			if dup != null:
				dup.content_margin_top = pad_v
				dup.content_margin_bottom = pad_v
				le.add_theme_stylebox_override(st, dup)

func _make_inline_field_row(caption: String, ctrl: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := CrooksTheme.make_label(caption, 13, CrooksTheme.PARCHMENT, false, true)
	lbl.custom_minimum_size = Vector2(54, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ctrl)
	return row

func _build_join_code_card(parent: Control) -> void:
	# Signature deep burgundy velvet riveted poker card!
	_join_card = PanelContainer.new()
	_join_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(18.0, 13.0, true))
	CrooksTheme.attach_poker_frame(_join_card, CrooksTheme.BRASS_GOLD)
	parent.add_child(_join_card)

	_join_vbox = VBoxContainer.new()
	_join_vbox.add_theme_constant_override("separation", 8)
	_join_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_join_card.add_child(_join_vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_make_comic_title("输入 6 位房间码", 17, CrooksTheme.BRASS_HOT, 3))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hdr_sp)
	var sub_badge := CrooksTheme.make_gold_pill_badge("QUICK JOIN", CrooksTheme.BRASS_GOLD, true)
	sub_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(sub_badge)
	_join_vbox.add_child(hdr)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	code_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_join_vbox.add_child(code_row)

	_code_edit = CrooksTheme.make_input_field("A7K-9P2", Vector2(180, 36), true, false)
	_compact_input_padding(_code_edit, 3.0)
	_code_edit.max_length = 7
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.add_theme_font_size_override("font_size", 18)
	_code_edit.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_code_edit.text_changed.connect(_on_code_text_changed)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	code_row.add_child(_code_edit)

	_paste_btn = CrooksTheme.make_ghost_button("粘贴", 13, Vector2(62, 36), CrooksTheme.BRASS_GOLD)
	_paste_btn.pressed.connect(_on_paste_code)
	code_row.add_child(_paste_btn)

	var pwd_row := HBoxContainer.new()
	pwd_row.add_theme_constant_override("separation", 8)
	pwd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_join_vbox.add_child(pwd_row)

	_join_pwd_edit = CrooksTheme.make_input_field("房间密码（若无留空）", Vector2(140, 34), false, true)
	_compact_input_padding(_join_pwd_edit, 3.0)
	_join_pwd_edit.max_length = 24
	_join_pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_pwd_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	pwd_row.add_child(_join_pwd_edit)

	_join_code_btn = CrooksTheme.make_ghost_button("立即入桌", 13, Vector2(102, 34), CrooksTheme.BRASS_GOLD)
	_join_code_btn.pressed.connect(_on_join_code_pressed)
	pwd_row.add_child(_join_code_btn)

func _build_create_table_card(parent: Control) -> void:
	_create_card = PanelContainer.new()
	_create_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_create_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(18.0, 13.0, false))
	CrooksTheme.attach_poker_frame(_create_card, CrooksTheme.BRASS_GOLD)
	parent.add_child(_create_card)

	_create_vbox = VBoxContainer.new()
	_create_vbox.add_theme_constant_override("separation", 8)
	_create_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_card.add_child(_create_vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_make_comic_title("开设新牌桌", 17, CrooksTheme.BRASS_HOT, 3))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hdr_sp)
	var sub_badge := CrooksTheme.make_gold_pill_badge("HOST TABLE", CRIMSON_BADGE, true)
	sub_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(sub_badge)
	_create_vbox.add_child(hdr)

	var div := ColorRect.new()
	div.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.24)
	div.custom_minimum_size = Vector2(0, 2)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_vbox.add_child(div)

	# Room Name
	_room_name_edit = CrooksTheme.make_input_field("输入牌桌名称", Vector2(180, 34), false, false)
	_compact_input_padding(_room_name_edit, 3.0)
	_room_name_edit.max_length = 24
	_room_name_edit.text = "老千的牌桌"
	_room_name_edit.text_changed.connect(func(_t: String) -> void: _room_name_user_edited = true)
	_create_vbox.add_child(_make_inline_field_row("牌桌名", _room_name_edit))

	# Visibility toggle pills (公开 / 私密) + optional Password
	var vis_pwd_row := HBoxContainer.new()
	vis_pwd_row.add_theme_constant_override("separation", 6)
	vis_pwd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_vis_public_btn = _make_pill_toggle("公开", Vector2(58, 34))
	_vis_public_btn.pressed.connect(func() -> void: _set_create_visibility(true, true))
	vis_pwd_row.add_child(_vis_public_btn)

	_vis_private_btn = _make_pill_toggle("私密", Vector2(58, 34))
	_vis_private_btn.pressed.connect(func() -> void: _set_create_visibility(false, true))
	vis_pwd_row.add_child(_vis_private_btn)

	_create_pwd_edit = CrooksTheme.make_input_field("密码（选填）", Vector2(100, 34), false, true)
	_compact_input_padding(_create_pwd_edit, 3.0)
	_create_pwd_edit.max_length = 24
	_create_pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_pwd_row.add_child(_create_pwd_edit)

	_create_vbox.add_child(_make_inline_field_row("可见性", vis_pwd_row))

	# 3 Chunky Rule Preset Pills
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_preset_btns.clear()
	for pid in ["standard", "blitz", "chaos"]:
		var pb := _make_pill_toggle(str(PRESET_LABELS[pid]), Vector2(76, 34))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_pid: String = pid
		pb.pressed.connect(func() -> void: _set_create_preset(cap_pid, true))
		p_row.add_child(pb)
		_create_preset_btns[pid] = pb
	_create_vbox.add_child(_make_inline_field_row("规则", p_row))

	# NEW Live「牌局契约」Preview Plaque (eliminates 300px dead void at 900p/1080p; hidden < 780p!)
	_build_contract_preview_plaque(_create_vbox)

	# Compact fallback spacer (only visible when contract plaque hides at 720p)
	_create_spacer = Control.new()
	_create_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_create_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_spacer.visible = false
	_create_vbox.add_child(_create_spacer)

	# Iconic crimson-gold 3D beveled poker CTA (do NOT override styleboxes!)
	_create_cta_btn = CrooksTheme.make_primary_brass_cta("创建牌桌", Vector2(220, 44))
	_create_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_cta_btn.pressed.connect(_on_create_pressed)
	_create_vbox.add_child(_create_cta_btn)

func _build_contract_preview_plaque(parent: Control) -> void:
	_contract_plaque = PanelContainer.new()
	_contract_plaque.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_plaque.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_contract_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.215, 0.068, 0.098, 0.92)
	psb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.72)
	psb.border_width_left = 2
	psb.border_width_right = 2
	psb.border_width_top = 2
	psb.border_width_bottom = 4
	psb.set_corner_radius_all(7)
	psb.shadow_color = Color(0.03, 0.015, 0.018, 0.65)
	psb.shadow_size = 6
	psb.shadow_offset = Vector2(0, 3)
	psb.content_margin_left = 14.0
	psb.content_margin_right = 14.0
	psb.content_margin_top = 10.0
	psb.content_margin_bottom = 10.0
	_contract_plaque.add_theme_stylebox_override("panel", psb)
	parent.add_child(_contract_plaque)

	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 10)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contract_plaque.add_child(cv)

	# Contract Header Row
	var c_hdr := HBoxContainer.new()
	c_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	c_hdr.add_theme_constant_override("separation", 8)
	c_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(c_hdr)

	var diamond := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(10, 10))
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c_hdr.add_child(diamond)

	c_hdr.add_child(_make_comic_title("牌局契约", 15, CrooksTheme.BRASS_HOT, 2))

	_contract_tagline_lbl = CrooksTheme.make_label("经典黑箱博弈 · 稳健算计", 12, CrooksTheme.PARCHMENT, false, false)
	_contract_tagline_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_tagline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_contract_tagline_lbl.clip_text = true
	c_hdr.add_child(_contract_tagline_lbl)

	var c_rule := ColorRect.new()
	c_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.32)
	c_rule.custom_minimum_size = Vector2(0, 1)
	c_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(c_rule)

	# Body Row: 2x2 Chunky Gold-Trimmed Stat Badges + Mini Tarot Cheat Card Thumbnails
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 12)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(body)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(grid)

	_contract_stat_lbls.clear()
	for key_pair in [
		["chips", "初始 $1,000"],
		["rent", "基准房租 $1,000"],
		["rounds", "3 轮 / 夜"],
		["timeout", "60s 限时"],
	]:
		var sk: String = str(key_pair[0])
		var stxt: String = str(key_pair[1])
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.115, 0.082, 0.092, 0.94)
		csb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.68)
		csb.border_width_left = 2
		csb.border_width_right = 2
		csb.border_width_top = 1
		csb.border_width_bottom = 3
		csb.set_corner_radius_all(5)
		csb.content_margin_left = 8.0
		csb.content_margin_right = 8.0
		csb.content_margin_top = 5.0
		csb.content_margin_bottom = 5.0
		chip.add_theme_stylebox_override("panel", csb)
		var slbl := CrooksTheme.make_label(stxt, 12, CrooksTheme.BRASS_HOT, false, true)
		slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slbl.clip_text = true
		chip.add_child(slbl)
		grid.add_child(chip)
		_contract_stat_lbls[sk] = slbl

	# Right: Crisp unstretched mini tarot icons (card-peek.jpg & card-swap.jpg)
	var tarot_col := VBoxContainer.new()
	tarot_col.alignment = BoxContainer.ALIGNMENT_CENTER
	tarot_col.add_theme_constant_override("separation", 4)
	tarot_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(tarot_col)

	var tarot_row := HBoxContainer.new()
	tarot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tarot_row.add_theme_constant_override("separation", 6)
	tarot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tarot_col.add_child(tarot_row)

	tarot_row.add_child(_make_mini_tarot_card(CrooksTheme.TEX_CARD_PEEK, "透视老千牌"))
	tarot_row.add_child(_make_mini_tarot_card(CrooksTheme.TEX_CARD_SWAP, "偷换老千牌"))

	var tarot_cap := CrooksTheme.make_label("老千牌启用", 10, CrooksTheme.BRASS_GOLD, false, true)
	tarot_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tarot_col.add_child(tarot_cap)

func _make_mini_tarot_card(tex_path: String, tip: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(42, 58)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.tooltip_text = tip
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.05, 1.0)
	sb.border_color = CrooksTheme.BRASS_GOLD
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2.0)
	sb.shadow_color = Color(0.03, 0.015, 0.015, 0.72)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	card.add_theme_stylebox_override("panel", sb)

	var tr := TextureRect.new()
	tr.texture = CrooksTheme.load_tex(tex_path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(tr)
	return card

func _refresh_contract_plaque() -> void:
	var info: Dictionary = PRESET_CONTRACTS.get(_create_preset, PRESET_CONTRACTS["standard"])
	if _contract_tagline_lbl != null:
		_contract_tagline_lbl.text = str(info.get("tagline", ""))
	for sk in ["chips", "rent", "rounds", "timeout"]:
		if _contract_stat_lbls.has(sk):
			var lbl: Label = _contract_stat_lbls[sk]
			lbl.text = str(info.get(sk, ""))

func _update_responsive_contract() -> void:
	if _contract_plaque == null:
		return
	var vh: float = size.y
	if vh <= 10.0:
		vh = get_viewport_rect().size.y
	var compact := vh > 10.0 and vh < 780.0
	_is_compact_720 = compact
	_contract_plaque.visible = not compact
	if _create_spacer != null:
		_create_spacer.visible = compact
	if _right_col != null:
		_right_col.add_theme_constant_override("separation", 8 if compact else 12)
	if _join_card != null:
		_join_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0 if compact else 18.0, 10.0 if compact else 13.0, true))
	if _join_vbox != null:
		_join_vbox.add_theme_constant_override("separation", 6 if compact else 8)
	if _create_card != null:
		_create_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0 if compact else 18.0, 10.0 if compact else 13.0, false))
	if _create_vbox != null:
		_create_vbox.add_theme_constant_override("separation", 6 if compact else 8)
	if _root_margin != null:
		_root_margin.add_theme_constant_override("margin_top", 8 if compact else 12)
		_root_margin.add_theme_constant_override("margin_bottom", 6 if compact else 10)

func _build_footer() -> void:
	var footer := HBoxContainer.new()
	footer.custom_minimum_size = Vector2(0, 26)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 10)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(footer)

	footer.add_child(_LiveStatDot.new())

	_stats_lbl = CrooksTheme.make_label("在线酒客 0 · 活跃牌桌 0", 12, CrooksTheme.PARCHMENT, false, true)
	_stats_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_stats_lbl)

	_feedback_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BLOOD_DANGER, false, true)
	_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback_lbl.clip_text = true
	footer.add_child(_feedback_lbl)

	_lan_link_btn = Button.new()
	_lan_link_btn.text = "局域网 / IP 直连 ▸"
	_lan_link_btn.flat = true
	_lan_link_btn.focus_mode = Control.FOCUS_ALL
	_lan_link_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_link_sb := StyleBoxEmpty.new()
	empty_link_sb.content_margin_left = 4.0
	empty_link_sb.content_margin_right = 4.0
	empty_link_sb.content_margin_top = 1.0
	empty_link_sb.content_margin_bottom = 1.0
	_lan_link_btn.add_theme_stylebox_override("normal", empty_link_sb)
	_lan_link_btn.add_theme_stylebox_override("hover", empty_link_sb)
	_lan_link_btn.add_theme_stylebox_override("focus", empty_link_sb)
	_lan_link_btn.add_theme_stylebox_override("pressed", empty_link_sb)
	_lan_link_btn.add_theme_font_override("font", CrooksTheme.zh_regular())
	_lan_link_btn.add_theme_font_size_override("font_size", 12)
	_lan_link_btn.add_theme_color_override("font_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.80))
	_lan_link_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	_lan_link_btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	_lan_link_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		lan_fallback_requested.emit()
	)
	footer.add_child(_lan_link_btn)

func _make_pill_toggle(label_txt: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", CrooksTheme.zh_bold())
	b.add_theme_font_size_override("font_size", 13)
	_style_pill_toggle(b, false)
	return b

func _make_pill_box(active: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 3.0
	if active:
		sb.bg_color = Color(0.92, 0.70, 0.28, 1.0) if hover else Color(0.84, 0.62, 0.22, 1.0)
		sb.border_color = Color(0.08, 0.04, 0.03, 1.0)
		sb.shadow_color = Color(0.04, 0.02, 0.015, 0.55)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
	elif hover:
		sb.bg_color = Color(0.22, 0.16, 0.18, 0.98)
		sb.border_color = CrooksTheme.BRASS_GOLD
	else:
		sb.bg_color = Color(0.145, 0.112, 0.125, 0.95)
		sb.border_color = Color(0.055, 0.035, 0.040, 1.0)
	return sb

func _style_pill_toggle(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _make_pill_box(active, false))
	btn.add_theme_stylebox_override("hover", _make_pill_box(active, true))
	btn.add_theme_stylebox_override("focus", _make_pill_box(active, true))
	btn.add_theme_stylebox_override("pressed", _make_pill_box(true, true))
	var dark_ink := Color(0.09, 0.045, 0.025)
	btn.add_theme_color_override("font_color", dark_ink if active else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", dark_ink if active else CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", dark_ink if active else CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_pressed_color", dark_ink)

func _set_filter(fid: String, play_sfx: bool) -> void:
	_active_filter = fid
	if play_sfx:
		ui_sfx.emit("click")
	for raw_key in _filter_btns.keys():
		var k: String = str(raw_key)
		var btn: Button = _filter_btns[k]
		CrooksTheme.set_underline_tab_active(btn, k == _active_filter)

func _set_create_visibility(is_public: bool, play_sfx: bool) -> void:
	_create_is_public = is_public
	if play_sfx:
		ui_sfx.emit("click")
	_style_pill_toggle(_vis_public_btn, is_public)
	_style_pill_toggle(_vis_private_btn, not is_public)

func _set_create_preset(preset_id: String, play_sfx: bool) -> void:
	if not PRESET_LABELS.has(preset_id):
		return
	_create_preset = preset_id
	if play_sfx:
		ui_sfx.emit("click")
	for raw_k in _create_preset_btns.keys():
		var k: String = str(raw_k)
		var pb: Button = _create_preset_btns[k]
		_style_pill_toggle(pb, k == _create_preset)
	_refresh_contract_plaque()

func _build_filters_dict() -> Dictionary:
	var status := "all"
	var preset := "all"
	if _active_filter == "lobby":
		status = "lobby"
	elif PRESET_LABELS.has(_active_filter):
		preset = _active_filter
	return {
		"status": status,
		"preset": preset,
		"q": _search_edit.text.strip_edges() if _search_edit != null else "",
	}

func _emit_refresh() -> void:
	refresh_rooms_requested.emit(_build_filters_dict())

func _on_code_text_changed(new_text: String) -> void:
	if _updating_code_text:
		return
	var upper := new_text.to_upper()
	if upper != new_text:
		_updating_code_text = true
		var caret := _code_edit.caret_column
		_code_edit.text = upper
		_code_edit.caret_column = mini(caret, upper.length())
		_updating_code_text = false

func _on_paste_code() -> void:
	ui_sfx.emit("click")
	var raw := DisplayServer.clipboard_get().strip_edges().to_upper().replace(" ", "")
	if raw.length() > 7:
		raw = raw.replace("-", "").substr(0, 6)
	_code_edit.text = raw
	_code_edit.grab_focus()
	_code_edit.caret_column = raw.length()

func _on_join_code_pressed() -> void:
	if _busy:
		return
	ui_sfx.emit("click")
	var clean_code := _code_edit.text.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean_code.length() < 4:
		set_error("请输入完整的 6 位房间码")
		_code_edit.grab_focus()
		return
	set_error("")
	join_by_code_requested.emit(clean_code, _join_pwd_edit.text)

func _on_create_pressed() -> void:
	if _busy:
		return
	ui_sfx.emit("click")
	var rname := _room_name_edit.text.strip_edges()
	if rname.is_empty():
		var nick := str(_user.get("nickname", "老千")).strip_edges()
		rname = "%s的牌桌" % (nick if not nick.is_empty() else "老千")
	set_error("")
	create_room_requested.emit({
		"name": rname,
		"is_public": _create_is_public,
		"password": _create_pwd_edit.text,
		"preset": _create_preset,
	})

func _make_room_row_style(hovered: bool, dim: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if hovered and not dim:
		sb.bg_color = Color(0.24, 0.115, 0.145, 0.98)
		sb.border_color = CrooksTheme.BRASS_GOLD
		sb.shadow_color = Color(CrooksTheme.BRASS_GOLD.r * 0.32, CrooksTheme.BRASS_GOLD.g * 0.22, 0.08, 0.45)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.bg_color = Color(0.115, 0.090, 0.100, 0.72) if dim else Color(0.155, 0.112, 0.126, 0.96)
		sb.border_color = Color(0.055, 0.032, 0.038, 1.0)
		sb.shadow_color = Color(0.03, 0.015, 0.018, 0.55)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb

func _make_room_row_card(room: Dictionary) -> PanelContainer:
	var code: String = str(room.get("code", "")).strip_edges().to_upper()
	var rname: String = str(room.get("name", "酒馆牌桌")).strip_edges()
	if rname.is_empty():
		rname = "酒馆牌桌"
	var host_nick: String = str(room.get("host_nickname", "神秘房主")).strip_edges()
	var preset: String = str(room.get("preset", "standard"))
	var preset_lbl: String = str(PRESET_LABELS.get(preset, "自定义"))
	var has_pwd: bool = bool(room.get("has_password", false))
	var status: String = str(room.get("status", "lobby"))
	var pcount: int = int(room.get("player_count", 1))
	var max_p: int = maxi(1, int(room.get("max_players", 4)))
	var can_join: bool = (status == "lobby") and (pcount < max_p)

	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var norm_sb := _make_room_row_style(false, not can_join)
	var hov_sb := _make_room_row_style(true, not can_join)
	row.add_theme_stylebox_override("panel", norm_sb)
	row.mouse_entered.connect(func() -> void:
		if can_join:
			row.add_theme_stylebox_override("panel", hov_sb)
	)
	row.mouse_exited.connect(func() -> void:
		row.add_theme_stylebox_override("panel", norm_sb)
	)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hbox)

	# Room Name (bold) + Host Nickname subtitle
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info)

	var name_lbl := CrooksTheme.make_label(rname, 16, CrooksTheme.BRASS_HOT if can_join else CrooksTheme.ASH_MUTED, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(name_lbl)

	var sub_lbl := CrooksTheme.make_label("房主 · %s" % host_nick, 12, CrooksTheme.ASH_MUTED, false, false)
	sub_lbl.clip_text = true
	info.add_child(sub_lbl)

	# Crimson / Gold Mode Badge via CrooksTheme.make_gold_pill_badge
	var badge_accent := CrooksTheme.BRASS_GOLD
	if preset == "blitz":
		badge_accent = CRIMSON_BADGE
	elif preset == "chaos":
		badge_accent = CrooksTheme.BLOOD_DANGER
	var p_pill := CrooksTheme.make_gold_pill_badge(preset_lbl, badge_accent, false)
	p_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(p_pill)

	# Poker-Chip Occupancy Dots + Bold Cinzel X/4
	var occ_box := HBoxContainer.new()
	occ_box.alignment = BoxContainer.ALIGNMENT_CENTER
	occ_box.add_theme_constant_override("separation", 6)
	occ_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	occ_box.add_child(_SeatDotsGlyph.new(pcount, max_p))
	var cnt_lbl := CrooksTheme.make_label("%d/%d" % [pcount, max_p], 14, CrooksTheme.BRASS_HOT if can_join else CrooksTheme.ASH_MUTED, true, true)
	cnt_lbl.custom_minimum_size = Vector2(32, 0)
	cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	occ_box.add_child(cnt_lbl)
	hbox.add_child(occ_box)

	# Padlock Icon if Password Protected
	if has_pwd:
		var lock_ic := _LockGlyph.new()
		lock_ic.tooltip_text = "需要房间密码"
		hbox.add_child(lock_ic)

	# Chunky Beveled Game Button
	var join_txt := "加入" if can_join else ("满员" if pcount >= max_p else "局中")
	var join_btn := CrooksTheme.make_ghost_button(join_txt, 13, Vector2(72, 32), CrooksTheme.BRASS_GOLD if can_join else CrooksTheme.ASH_MUTED)
	join_btn.disabled = (not can_join) or _busy
	var cap_code: String = code
	var cap_pwd: bool = has_pwd
	join_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		if cap_pwd:
			_code_edit.text = CrooksTheme.format_room_code(cap_code)
			_join_pwd_edit.text = ""
			_join_pwd_edit.grab_focus()
			set_error("房间 %s 需要密码，请在右侧输入密码后点击「立即入桌」" % CrooksTheme.format_room_code(cap_code))
		else:
			set_error("")
			join_by_code_requested.emit(cap_code, "")
	)
	hbox.add_child(join_btn)

	return row

# --- Public API ---

func show_screen(animate := true) -> void:
	_update_responsive_contract()
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _root_vbox, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	if is_inside_tree():
		_create_cta_btn.grab_focus()

func hide_screen(animate := true) -> void:
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _root_vbox, 10.0)
	else:
		visible = false

func set_user(user: Dictionary, online: bool = true) -> void:
	_user = user.duplicate(true)
	if _account_badge != null:
		_account_badge.set_user(_user, online)
	if not _room_name_user_edited and _room_name_edit != null:
		var nick := str(_user.get("nickname", _user.get("username", ""))).strip_edges()
		if not nick.is_empty():
			_room_name_edit.text = "%s的牌桌" % nick

func set_rooms(rooms: Array, stats: Dictionary) -> void:
	_rooms = rooms.duplicate(true)
	if _rooms_list == null:
		return
	for ch in _rooms_list.get_children():
		_rooms_list.remove_child(ch)
		ch.queue_free()

	for raw_r in _rooms:
		if raw_r is Dictionary:
			_rooms_list.add_child(_make_room_row_card(raw_r as Dictionary))

	_empty_state.visible = _rooms.is_empty()

	var online_users := int(stats.get("online_users", 0))
	var active_rooms := int(stats.get("active_rooms", _rooms.size()))
	_stats_lbl.text = "在线酒客 %d · 活跃牌桌 %d" % [online_users, active_rooms]

func set_busy(busy: bool, msg: String = "") -> void:
	_busy = busy
	if _create_cta_btn == null:
		return
	_refresh_btn.disabled = busy
	_join_code_btn.disabled = busy
	_create_cta_btn.disabled = busy
	_paste_btn.disabled = busy
	_code_edit.editable = not busy
	_join_pwd_edit.editable = not busy
	_room_name_edit.editable = not busy
	_create_pwd_edit.editable = not busy
	if busy:
		var trimmed := msg.strip_edges()
		_feedback_lbl.text = trimmed if not trimmed.is_empty() else "正在与酒馆服务器联络…"
		_feedback_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	else:
		if _feedback_lbl.get_theme_color("font_color") == CrooksTheme.BRASS_GOLD:
			_feedback_lbl.text = ""

func set_error(msg: String) -> void:
	if _feedback_lbl == null:
		return
	var trimmed := msg.strip_edges()
	_feedback_lbl.text = trimmed
	_feedback_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
