class_name LobbyHubScreen
extends Control

## Online Tavern Lounge (`联机酒馆广场`) for Crook's Bar — AAA Noir Editorial UI.
## - ZERO raw IP/Port exposed in main UI (tucked-away LAN fallback link at bottom-right).
## - Soft obsidian velvet scrim (0.72 alpha) over the wide 3D tavern table.
## - Borderless top bar & footer; clean 2-column glass layout (60% Public Tables / 40% Quick Join + Host Table).
## - Sleek hoverable hairline rows with zero box-in-box clutter.
## - Cleanly responsive across 1280x720, 1600x900, and 1920x1080.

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

## Custom-drawn brass padlock icon for password-protected rooms (zero emojis!)
class _LockGlyph extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(14, 15)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BRASS_GOLD
		draw_arc(Vector2(c.x, c.y - 2.2), 3.6, PI, TAU, 14, col, 1.5, true)
		var body := Rect2(Vector2(c.x - 4.8, c.y - 1.5), Vector2(9.6, 7.6))
		draw_rect(body, Color(col.r, col.g, col.b, 0.22), true)
		draw_rect(body, col, false, 1.3)
		draw_circle(Vector2(c.x, c.y + 2.2), 1.3, CrooksTheme.BRASS_HOT)

## Custom-drawn 4-seat occupancy dot strip (zero ASCII circles!)
class _SeatDotsGlyph extends Control:
	var occupied := 1:
		set(v):
			occupied = clampi(v, 0, 4)
			queue_redraw()
	var capacity := 4

	func _init(p_occ := 1, p_cap := 4) -> void:
		occupied = clampi(p_occ, 0, p_cap)
		capacity = maxi(1, p_cap)
		custom_minimum_size = Vector2(44, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := 3.4
		var spacing := 10.6
		var start_x := (size.x - spacing * float(capacity - 1)) * 0.5
		var cy := size.y * 0.5
		for i in range(capacity):
			var p := Vector2(start_x + float(i) * spacing, cy)
			if i < occupied:
				draw_circle(p, r, CrooksTheme.BRASS_GOLD)
				draw_circle(p, r * 0.42, CrooksTheme.BRASS_HOT)
			else:
				draw_circle(p, r, Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.55))
				draw_arc(p, r, 0.0, TAU, 16, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55), 1.2, true)

## Small live green beacon dot for footer stats
class _LiveStatDot extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(9, 9)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 4.2, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.28))
		draw_circle(c, 2.4, CrooksTheme.FELT_SAFE)

var _root_vbox: VBoxContainer
var _back_btn: Button
var _account_badge: AccountBadge

# Left column (Public Tables Glass Card)
var _filter_btns: Dictionary = {}  # id -> Button
var _active_filter := "all"        # "all" | "lobby" | "standard" | "blitz" | "chaos"
var _search_edit: LineEdit
var _refresh_btn: Button
var _rooms_list: VBoxContainer
var _empty_state: CenterContainer

# Right column Card 1 (Join by Code)
var _code_edit: LineEdit
var _paste_btn: Button
var _join_pwd_edit: LineEdit
var _join_code_btn: Button
var _updating_code_text := false

# Right column Card 2 (Create Table)
var _room_name_edit: LineEdit
var _vis_public_btn: Button
var _vis_private_btn: Button
var _create_pwd_edit: LineEdit
var _create_preset_btns: Dictionary = {}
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

func _build_ui() -> void:
	# 1. Soft dark obsidian velvet scrim (~0.72 alpha) over wide 3D tavern table
	var scrim := TextureRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.66),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.72),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.82),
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
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 8)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_root_vbox)

	_build_top_bar()
	_build_main_columns()
	_build_footer()

func _build_top_bar() -> void:
	# Borderless floating editorial top bar (no opaque rectangle!)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 42)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(bar)

	_back_btn = CrooksTheme.make_ghost_button("← 返回大厅", 14, Vector2(104, 34), CrooksTheme.PARCHMENT)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		back_requested.emit()
	)
	bar.add_child(_back_btn)

	var vsep := ColorRect.new()
	vsep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	vsep.custom_minimum_size = Vector2(1, 20)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(vsep)

	var title_group := HBoxContainer.new()
	title_group.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_group.add_theme_constant_override("separation", 10)
	title_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(title_group)

	var zh_lbl := CrooksTheme.make_label("联机酒馆广场", 22, CrooksTheme.PARCHMENT, false, true)
	zh_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_group.add_child(zh_lbl)

	var en_lbl := CrooksTheme.make_label("TAVERN LOUNGE", 11, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.80), true, true)
	en_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_group.add_child(en_lbl)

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
	cols.add_theme_constant_override("separation", 24)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(cols)

	# --- LEFT 60%: Public Tables Glass Card ---
	var ledger := PanelContainer.new()
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ledger.size_flags_stretch_ratio = 1.50
	ledger.add_theme_stylebox_override("panel", CrooksTheme.make_glass_card_style(22.0, 18.0, true, 0.82))
	cols.add_child(ledger)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ledger.add_child(lv)

	# Header Row 1: Title + Compact Search + Refresh Ghost Button
	var l_head := HBoxContainer.new()
	l_head.alignment = BoxContainer.ALIGNMENT_CENTER
	l_head.add_theme_constant_override("separation", 10)
	l_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(l_head)

	var l_title := CrooksTheme.make_label("公开牌桌", 16, CrooksTheme.BRASS_HOT, false, true)
	l_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_head.add_child(l_title)

	var l_sub := CrooksTheme.make_label("PUBLIC TABLES", 10, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72), true, true)
	l_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_head.add_child(l_sub)

	var head_sp := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l_head.add_child(head_sp)

	_search_edit = CrooksTheme.make_input_field("搜索房名 / 房主 / 房码", Vector2(180, 32), false, false)
	_compact_input_padding(_search_edit, 4.0)
	_search_edit.custom_minimum_size = Vector2(196, 32)
	_search_edit.text_submitted.connect(func(_t: String) -> void: _emit_refresh())
	l_head.add_child(_search_edit)

	_refresh_btn = CrooksTheme.make_ghost_button("刷新", 13, Vector2(64, 32), CrooksTheme.BRASS_GOLD)
	_refresh_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_emit_refresh()
	)
	l_head.add_child(_refresh_btn)

	# Header Row 2: Minimalist Underline Filter Tabs over Hairline
	var tabs_wrap := VBoxContainer.new()
	tabs_wrap.add_theme_constant_override("separation", 0)
	tabs_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(tabs_wrap)

	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 18)
	frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs_wrap.add_child(frow)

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

	var baseline := ColorRect.new()
	baseline.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.14)
	baseline.custom_minimum_size = Vector2(0, 1)
	baseline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs_wrap.add_child(baseline)

	# Scrollable Public Room List + Empty State Stack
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
	_rooms_list.add_theme_constant_override("separation", 2)
	_rooms_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_rooms_list)

	_empty_state = CenterContainer.new()
	_empty_state.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_holder.add_child(_empty_state)

	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 8)
	ev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_state.add_child(ev)

	var e_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 96.0, 1.0, true, true, 0.40)
	e_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ev.add_child(e_rule)

	var e_title := CrooksTheme.make_label("暂无公开牌桌", 17, CrooksTheme.PARCHMENT, false, true)
	e_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(e_title)

	var e_sub := CrooksTheme.make_label("在右侧开设一张新牌桌，或输入朋友的 6 位房间码入座", 13, CrooksTheme.ASH_MUTED, false, false)
	e_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(e_sub)

	# --- RIGHT 40%: 2 Stacked Glass Cards (10px separation for clean 720p fit) ---
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 10)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(right_col)

	_build_join_code_card(right_col)
	_build_create_table_card(right_col)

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
	var lbl := CrooksTheme.make_label(caption, 12, CrooksTheme.ASH_MUTED, false, false)
	lbl.custom_minimum_size = Vector2(54, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ctrl)
	return row

func _build_join_code_card(parent: Control) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", CrooksTheme.make_glass_card_style(18.0, 12.0, false, 0.82))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(CrooksTheme.make_label("输入 6 位房间码", 15, CrooksTheme.BRASS_HOT, false, true))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hdr_sp)
	var sub := CrooksTheme.make_label("QUICK JOIN", 10, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72), true, true)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(sub)
	v.add_child(hdr)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	code_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(code_row)

	_code_edit = CrooksTheme.make_input_field("A7K-9P2", Vector2(180, 34), true, false)
	_compact_input_padding(_code_edit, 3.0)
	_code_edit.max_length = 7
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.add_theme_font_size_override("font_size", 17)
	_code_edit.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_code_edit.text_changed.connect(_on_code_text_changed)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	code_row.add_child(_code_edit)

	_paste_btn = CrooksTheme.make_ghost_button("粘贴", 13, Vector2(58, 34), CrooksTheme.ASH_MUTED)
	_paste_btn.pressed.connect(_on_paste_code)
	code_row.add_child(_paste_btn)

	var pwd_row := HBoxContainer.new()
	pwd_row.add_theme_constant_override("separation", 8)
	pwd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pwd_row)

	_join_pwd_edit = CrooksTheme.make_input_field("房间密码（若无留空）", Vector2(140, 32), false, true)
	_compact_input_padding(_join_pwd_edit, 3.0)
	_join_pwd_edit.max_length = 24
	_join_pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_pwd_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	pwd_row.add_child(_join_pwd_edit)

	_join_code_btn = CrooksTheme.make_ghost_button("立即入桌", 13, Vector2(96, 32), CrooksTheme.BRASS_GOLD)
	_join_code_btn.pressed.connect(_on_join_code_pressed)
	pwd_row.add_child(_join_code_btn)

func _build_create_table_card(parent: Control) -> void:
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CrooksTheme.make_glass_card_style(18.0, 12.0, true, 0.82))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(CrooksTheme.make_label("开设新牌桌", 15, CrooksTheme.BRASS_HOT, false, true))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hdr_sp)
	var sub := CrooksTheme.make_label("HOST A TABLE", 10, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72), true, true)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(sub)
	v.add_child(hdr)

	var div := ColorRect.new()
	div.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.14)
	div.custom_minimum_size = Vector2(0, 1)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(div)

	# Room Name (compact inline row for guaranteed 720p vertical fit)
	_room_name_edit = CrooksTheme.make_input_field("输入牌桌名称", Vector2(180, 32), false, false)
	_compact_input_padding(_room_name_edit, 3.0)
	_room_name_edit.max_length = 24
	_room_name_edit.text = "老千的牌桌"
	_room_name_edit.text_changed.connect(func(_t: String) -> void: _room_name_user_edited = true)
	v.add_child(_make_inline_field_row("牌桌名", _room_name_edit))

	# Compact row: Visibility toggle pills (公开 / 私密) + optional Password
	var vis_pwd_row := HBoxContainer.new()
	vis_pwd_row.add_theme_constant_override("separation", 6)
	vis_pwd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_vis_public_btn = _make_pill_toggle("公开", Vector2(56, 32))
	_vis_public_btn.pressed.connect(func() -> void: _set_create_visibility(true, true))
	vis_pwd_row.add_child(_vis_public_btn)

	_vis_private_btn = _make_pill_toggle("私密", Vector2(56, 32))
	_vis_private_btn.pressed.connect(func() -> void: _set_create_visibility(false, true))
	vis_pwd_row.add_child(_vis_private_btn)

	_create_pwd_edit = CrooksTheme.make_input_field("密码（选填）", Vector2(100, 32), false, true)
	_compact_input_padding(_create_pwd_edit, 3.0)
	_create_pwd_edit.max_length = 24
	_create_pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_pwd_row.add_child(_create_pwd_edit)

	v.add_child(_make_inline_field_row("可见性", vis_pwd_row))

	# 3 Clean Rule Preset Pills
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_preset_btns.clear()
	for pid in ["standard", "blitz", "chaos"]:
		var pb := _make_pill_toggle(str(PRESET_LABELS[pid]), Vector2(74, 32))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_pid: String = pid
		pb.pressed.connect(func() -> void: _set_create_preset(cap_pid, true))
		p_row.add_child(pb)
		_create_preset_btns[pid] = pb
	v.add_child(_make_inline_field_row("规则", p_row))

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sp)

	# Full-width solid burnished antique-gold CTA (NO make_brass_button_style override!)
	_create_cta_btn = CrooksTheme.make_primary_brass_cta("创建牌桌", Vector2(220, 40))
	_create_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_cta_btn.pressed.connect(_on_create_pressed)
	v.add_child(_create_cta_btn)

func _build_footer() -> void:
	# Clean borderless footer
	var footer := HBoxContainer.new()
	footer.custom_minimum_size = Vector2(0, 24)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 10)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(footer)

	footer.add_child(_LiveStatDot.new())

	_stats_lbl = CrooksTheme.make_label("在线酒客 0 · 活跃牌桌 0", 12, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.82), false, false)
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
	_lan_link_btn.add_theme_color_override("font_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.70))
	_lan_link_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_GOLD)
	_lan_link_btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_GOLD)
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
	sb.set_border_width_all(1)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	if active:
		sb.bg_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.18 if not hover else 0.24)
		sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.78)
	elif hover:
		sb.bg_color = Color(1.0, 0.941, 0.831, 0.08)
		sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.36)
	else:
		sb.bg_color = Color(1.0, 0.941, 0.831, 0.03)
		sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.16)
	return sb

func _style_pill_toggle(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _make_pill_box(active, false))
	btn.add_theme_stylebox_override("hover", _make_pill_box(active, true))
	btn.add_theme_stylebox_override("focus", _make_pill_box(active, true))
	btn.add_theme_stylebox_override("pressed", _make_pill_box(true, true))
	btn.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if active else CrooksTheme.ASH_MUTED)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT if active else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT if active else CrooksTheme.PARCHMENT)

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
		sb.bg_color = Color(0.878, 0.706, 0.353, 0.10)
		sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.34)
	else:
		sb.bg_color = Color(1.0, 0.941, 0.831, 0.015 if dim else 0.03)
		sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.10)
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb

func _make_subtle_preset_style(accented: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.11 if accented else 0.05)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.28 if accented else 0.15)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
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

	# Room Name (15px parchment bold) + Host Nickname (12px muted)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info)

	var name_lbl := CrooksTheme.make_label(rname, 15, CrooksTheme.PARCHMENT if can_join else CrooksTheme.ASH_MUTED, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(name_lbl)

	var sub_lbl := CrooksTheme.make_label("房主 · %s" % host_nick, 12, Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.85), false, false)
	sub_lbl.clip_text = true
	info.add_child(sub_lbl)

	# Subtle Translucent Preset Pill
	var p_pill := PanelContainer.new()
	p_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_pill.add_theme_stylebox_override("panel", _make_subtle_preset_style(preset != "standard"))
	p_pill.add_child(CrooksTheme.make_label(preset_lbl, 11, CrooksTheme.BRASS_HOT if preset != "standard" else CrooksTheme.ASH_MUTED, false, true))
	hbox.add_child(p_pill)

	# Occupancy Dots + Cinzel X/4
	var occ_box := HBoxContainer.new()
	occ_box.alignment = BoxContainer.ALIGNMENT_CENTER
	occ_box.add_theme_constant_override("separation", 6)
	occ_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	occ_box.add_child(_SeatDotsGlyph.new(pcount, max_p))
	var cnt_lbl := CrooksTheme.make_label("%d/%d" % [pcount, max_p], 13, CrooksTheme.BRASS_HOT if can_join else CrooksTheme.ASH_MUTED, true, true)
	cnt_lbl.custom_minimum_size = Vector2(30, 0)
	cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	occ_box.add_child(cnt_lbl)
	hbox.add_child(occ_box)

	# Lock Icon if Password Protected (sleek inline glyph, zero chunky box!)
	if has_pwd:
		var lock_ic := _LockGlyph.new()
		lock_ic.tooltip_text = "需要房间密码"
		hbox.add_child(lock_ic)

	# Sleek Ghost Join Button
	var join_txt := "加入" if can_join else ("满员" if pcount >= max_p else "局中")
	var join_btn := CrooksTheme.make_ghost_button(join_txt, 13, Vector2(68, 30), CrooksTheme.BRASS_GOLD if can_join else CrooksTheme.ASH_MUTED)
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
