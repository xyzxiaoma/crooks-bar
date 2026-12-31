class_name LobbyHubScreen
extends Control

## Minimalist Online Tavern Lounge (`联机酒馆`) for Crook's Bar.
## - Clean centered floating layout (~900px max width) that lets the 3D tavern breathe around the edges.
## - One-row primary action bar: One-click [开设牌桌] (with collapsible optional settings) + compact [6位房间码] quick join.
## - Clean Public Tables list without noisy filter tabs, search bars, or permanent contract/password forms.
## - Zero raw IP/Port exposed in main UI (discreet LAN link at bottom-right).

signal back_requested
signal refresh_rooms_requested(filters: Dictionary)
signal create_room_requested(opts: Dictionary)
signal join_by_code_requested(code: String, password: String)
signal lan_fallback_requested
signal logout_requested
signal ui_sfx(key: String)

static func _preset_label(preset: String) -> String:
	match preset:
		"standard":
			return L10n.pick("标准酒馆", "Standard")
		"blitz":
			return L10n.pick("极速收租", "Blitz Rent")
		"chaos":
			return L10n.pick("疯狂老千", "Chaos Cheats")
		_:
			return L10n.pick("自定义", "Custom")

const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

## Custom-drawn brass padlock icon for password-protected rooms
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

## Custom-drawn 4-seat poker-chip occupancy strip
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
		var r := 4.8
		var spacing := 13.0
		var start_x := (size.x - spacing * float(capacity - 1)) * 0.5
		var cy := size.y * 0.5
		for i in range(capacity):
			var p := Vector2(start_x + float(i) * spacing, cy)
			if i < occupied:
				draw_circle(p + Vector2(0.0, 1.2), r + 0.5, Color(0.04, 0.02, 0.02, 0.85))
				draw_circle(p, r, CrooksTheme.BRASS_GOLD)
				draw_arc(p, r, 0.0, TAU, 18, Color(0.06, 0.03, 0.03), 1.3, true)
				draw_circle(p, r * 0.52, Color(0.62, 0.14, 0.17, 1.0))
				draw_circle(p, r * 0.22, CrooksTheme.BRASS_HOT)
			else:
				draw_circle(p, r - 0.3, Color(0.07, 0.05, 0.055, 0.88))
				draw_arc(p, r - 0.3, 0.0, TAU, 16, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.52), 1.2, true)

## Small live emerald beacon dot
class _LiveStatDot extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 4.2, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.30))
		draw_circle(c, 2.7, CrooksTheme.FELT_SAFE)
		draw_arc(c, 2.7, 0.0, TAU, 14, Color(0.05, 0.03, 0.03, 0.85), 1.0, true)

var _root_margin: MarginContainer
var _root_vbox: VBoxContainer
var _center_shell: VBoxContainer
var _back_btn: Button
var _account_badge: AccountBadge

# Primary Action Bar (One-click Create + Quick Room Code Join)
var _create_cta_btn: Button
var _opts_toggle_btn: Button
var _code_edit: LineEdit
var _paste_btn: Button
var _join_code_btn: Button
var _updating_code_text := false

# Collapsible Optional Create Settings Strip (hidden by default!)
var _create_opts_panel: PanelContainer
var _room_name_edit: LineEdit
var _vis_public_btn: Button
var _vis_private_btn: Button
var _create_pwd_edit: LineEdit
var _create_preset_btns: Dictionary = {}

# On-demand Join Password Strip (hidden unless joining a password-locked room!)
var _join_pwd_bar: PanelContainer
var _join_pwd_edit: LineEdit
var _join_pwd_cancel_btn: Button

# Public Tables List
var _refresh_btn: Button
var _rooms_list: VBoxContainer
var _empty_state: CenterContainer
var _stats_lbl: Label

# Footer
var _feedback_lbl: Label
var _lan_link_btn: Button

# State
var _user: Dictionary = {}
var _create_is_public := true
var _create_preset := "standard"
var _create_opts_open := false
var _busy := false
var _rooms: Array = []
var _last_stats: Dictionary = {"online_users": 0, "active_rooms": 0}
var _room_name_user_edited := false
var _i18n_refs: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))
	_set_create_visibility(true, false)
	_set_create_preset("standard", false)
	_set_create_opts_open(false, false)
	_set_join_pwd_visible(false)
	set_rooms([], {"online_users": 0, "active_rooms": 0})
	resized.connect(_update_responsive_shell)
	_update_responsive_shell()

func _make_comic_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT, outline_px := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", CrooksTheme.zh_black())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK_OUTLINE)
	l.add_theme_constant_override("outline_size", outline_px)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.012, 0.94))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l

func _build_ui() -> void:
	# 1. Soft radial vignette so the 3D warm lantern-lit tavern remains visible around the edges!
	var scrim := TextureRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.055, 0.028, 0.024, 0.34),
		Color(0.048, 0.024, 0.020, 0.56),
		Color(0.036, 0.018, 0.016, 0.78),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.45)
	gtex.fill_to = Vector2(1.05, 0.5)
	gtex.width = 256
	gtex.height = 192
	scrim.texture = gtex
	add_child(scrim)

	# 2. Padded Full-Screen Root
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 32)
	_root_margin.add_theme_constant_override("margin_right", 32)
	_root_margin.add_theme_constant_override("margin_top", 16)
	_root_margin.add_theme_constant_override("margin_bottom", 14)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 14)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(_root_vbox)

	_build_top_bar()
	_build_center_lounge()
	_build_footer()

func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 44)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(bar)

	_back_btn = CrooksTheme.make_ghost_button(L10n.pick("← 返回", "← Back"), 14, Vector2(92, 36), CrooksTheme.PARCHMENT)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(func() -> void:
		ui_sfx.emit("back")
		back_requested.emit()
	)
	bar.add_child(_back_btn)

	var vsep := ColorRect.new()
	vsep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.34)
	vsep.custom_minimum_size = Vector2(2, 20)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(vsep)

	var zh_lbl := _make_comic_title(L10n.pick("联机酒馆", "ONLINE LOUNGE"), 24, Color(0.988, 0.878, 0.545), 4)
	zh_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_i18n_refs["top_title"] = zh_lbl
	bar.add_child(zh_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)

	_account_badge = AccountBadge.new()
	_account_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_account_badge.logout_requested.connect(func() -> void: logout_requested.emit())
	_account_badge.ui_sfx.connect(func(key: String) -> void: ui_sfx.emit(key))
	bar.add_child(_account_badge)

func _build_center_lounge() -> void:
	# Center-constrained lounge container (~920px wide) so the 3D tavern breathes cleanly on both sides!
	var center_row := HBoxContainer.new()
	center_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_row.alignment = BoxContainer.ALIGNMENT_CENTER
	center_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(center_row)

	_center_shell = VBoxContainer.new()
	_center_shell.custom_minimum_size = Vector2(880, 0)
	_center_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_shell.add_theme_constant_override("separation", 12)
	_center_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_row.add_child(_center_shell)

	_build_action_bar(_center_shell)
	_build_collapsible_create_opts(_center_shell)
	_build_join_pwd_bar(_center_shell)
	_build_public_tables_panel(_center_shell)

func _build_action_bar(parent: Control) -> void:
	# One sleek dark-velvet ribbon housing BOTH core actions: [开设牌桌] + [房间码直入]
	var bar_panel := PanelContainer.new()
	bar_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0, 12.0, true))
	CrooksTheme.attach_poker_frame(bar_panel, CrooksTheme.BRASS_GOLD)
	parent.add_child(bar_panel)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(hbox)

	# Left: Primary One-Click Create Table CTA + Optional Settings Toggle
	_create_cta_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("开设牌桌", "CREATE TABLE"), Vector2(168, 42))
	_create_cta_btn.pressed.connect(_on_create_pressed)
	hbox.add_child(_create_cta_btn)

	_opts_toggle_btn = CrooksTheme.make_ghost_button(L10n.pick("建房设置 ▾", "Options ▾"), 13, Vector2(106, 40), CrooksTheme.PARCHMENT)
	_opts_toggle_btn.pressed.connect(func() -> void: _set_create_opts_open(not _create_opts_open, true))
	hbox.add_child(_opts_toggle_btn)

	var mid_sp := Control.new()
	mid_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(mid_sp)

	var sep := ColorRect.new()
	sep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.28)
	sep.custom_minimum_size = Vector2(1, 26)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(sep)

	# Right: Compact 6-char Room Code Quick Join (no permanent password field!)
	var code_lbl := CrooksTheme.make_label(L10n.pick("房码入座", "Room Code"), 13, CrooksTheme.ASH_MUTED, false, true)
	code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_i18n_refs["code_lbl"] = code_lbl
	hbox.add_child(code_lbl)

	_code_edit = CrooksTheme.make_input_field(L10n.pick("输入6位房码", "6-char code"), Vector2(158, 38), true, false)
	_compact_input_padding(_code_edit, 3.0)
	_code_edit.max_length = 7
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.add_theme_font_size_override("font_size", 16)
	_code_edit.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_code_edit.text_changed.connect(_on_code_text_changed)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	hbox.add_child(_code_edit)

	_paste_btn = CrooksTheme.make_ghost_button(L10n.pick("粘贴", "Paste"), 13, Vector2(62, 38), CrooksTheme.ASH_MUTED)
	_paste_btn.pressed.connect(_on_paste_code)
	hbox.add_child(_paste_btn)

	_join_code_btn = CrooksTheme.make_ghost_button(L10n.pick("加入", "Join"), 14, Vector2(78, 38), CrooksTheme.BRASS_GOLD)
	_join_code_btn.pressed.connect(_on_join_code_pressed)
	hbox.add_child(_join_code_btn)

func _build_collapsible_create_opts(parent: Control) -> void:
	# Compact 1-row optional drawer (hidden by default so the lounge stays effortless!)
	_create_opts_panel = PanelContainer.new()
	_create_opts_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0, 10.0, false))
	_create_opts_panel.visible = false
	parent.add_child(_create_opts_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_opts_panel.add_child(vbox)

	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 10)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(row1)

	var rname_lbl := CrooksTheme.make_label(L10n.pick("牌桌名", "Table"), 13, CrooksTheme.ASH_MUTED, false, true)
	_i18n_refs["rname_lbl"] = rname_lbl
	row1.add_child(rname_lbl)
	_room_name_edit = CrooksTheme.make_input_field(L10n.pick("输入牌桌名称", "Table name"), Vector2(180, 34), false, false)
	_compact_input_padding(_room_name_edit, 3.0)
	_room_name_edit.max_length = 24
	_room_name_edit.text = L10n.pick("老千的牌桌", "Crook's Table")
	_room_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_name_edit.text_changed.connect(func(_t: String) -> void: _room_name_user_edited = true)
	row1.add_child(_room_name_edit)

	var vis_lbl := CrooksTheme.make_label(L10n.pick("权限", "Access"), 13, CrooksTheme.ASH_MUTED, false, true)
	_i18n_refs["vis_lbl"] = vis_lbl
	row1.add_child(vis_lbl)
	_vis_public_btn = _make_pill_toggle(L10n.pick("公开", "Public"), Vector2(64, 34))
	_vis_public_btn.pressed.connect(func() -> void: _set_create_visibility(true, true))
	row1.add_child(_vis_public_btn)

	_vis_private_btn = _make_pill_toggle(L10n.pick("私密", "Private"), Vector2(64, 34))
	_vis_private_btn.pressed.connect(func() -> void: _set_create_visibility(false, true))
	row1.add_child(_vis_private_btn)

	_create_pwd_edit = CrooksTheme.make_input_field(L10n.pick("密码（选填）", "Password (opt.)"), Vector2(140, 34), false, true)
	_compact_input_padding(_create_pwd_edit, 3.0)
	_create_pwd_edit.max_length = 24
	row1.add_child(_create_pwd_edit)

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 8)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(row2)

	var preset_lbl := CrooksTheme.make_label(L10n.pick("玩法", "Mode"), 13, CrooksTheme.ASH_MUTED, false, true)
	_i18n_refs["preset_lbl"] = preset_lbl
	row2.add_child(preset_lbl)
	_create_preset_btns.clear()
	for pid in ["standard", "blitz", "chaos"]:
		var pb := _make_pill_toggle(_preset_label(pid), Vector2(104, 32))
		var cap_pid: String = pid
		pb.pressed.connect(func() -> void: _set_create_preset(cap_pid, true))
		row2.add_child(pb)
		_create_preset_btns[pid] = pb

	var hint_lbl := CrooksTheme.make_label(L10n.pick("（入座后也可随时调整规则）", "(Rules can also be edited in lobby)"), 12, CrooksTheme.ASH_MUTED, false, false)
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_i18n_refs["opts_hint"] = hint_lbl
	row2.add_child(hint_lbl)

func _build_join_pwd_bar(parent: Control) -> void:
	# Only appears when a player clicks a password-protected room!
	_join_pwd_bar = PanelContainer.new()
	_join_pwd_bar.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(16.0, 8.0, true))
	_join_pwd_bar.visible = false
	parent.add_child(_join_pwd_bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_join_pwd_bar.add_child(hbox)

	hbox.add_child(_LockGlyph.new())
	var pwd_cap := CrooksTheme.make_label(L10n.pick("该牌桌设有密码", "Password Required"), 13, CrooksTheme.BRASS_HOT, false, true)
	_i18n_refs["pwd_cap"] = pwd_cap
	hbox.add_child(pwd_cap)

	_join_pwd_edit = CrooksTheme.make_input_field(L10n.pick("输入房间密码后按回车加入", "Enter password & press Enter"), Vector2(220, 34), false, true)
	_compact_input_padding(_join_pwd_edit, 3.0)
	_join_pwd_edit.max_length = 24
	_join_pwd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_pwd_edit.text_submitted.connect(func(_t: String) -> void: _on_join_code_pressed())
	hbox.add_child(_join_pwd_edit)

	var ok_btn := CrooksTheme.make_ghost_button(L10n.pick("验证入座", "Join Table"), 13, Vector2(96, 34), CrooksTheme.BRASS_GOLD)
	ok_btn.pressed.connect(_on_join_code_pressed)
	_i18n_refs["pwd_ok"] = ok_btn
	hbox.add_child(ok_btn)

	_join_pwd_cancel_btn = CrooksTheme.make_ghost_button(L10n.t("common.cancel"), 13, Vector2(68, 34), CrooksTheme.ASH_MUTED)
	_join_pwd_cancel_btn.pressed.connect(func() -> void:
		ui_sfx.emit("back")
		_join_pwd_edit.text = ""
		_set_join_pwd_visible(false)
		set_error("")
	)
	hbox.add_child(_join_pwd_cancel_btn)

func _build_public_tables_panel(parent: Control) -> void:
	# Clean translucent dark wood/charcoal card for Public Tables (no redundant tabs or search!)
	var ledger := PanelContainer.new()
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.082, 0.056, 0.064, 0.84)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.48)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	ledger.add_theme_stylebox_override("panel", sb)
	parent.add_child(ledger)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ledger.add_child(lv)

	# Clean Header Row: Public Tables title + Live count + Refresh
	var l_head := HBoxContainer.new()
	l_head.alignment = BoxContainer.ALIGNMENT_CENTER
	l_head.add_theme_constant_override("separation", 10)
	l_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(l_head)

	var l_title := _make_comic_title(L10n.pick("公开牌桌", "PUBLIC TABLES"), 18, CrooksTheme.BRASS_HOT, 3)
	l_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_i18n_refs["pub_title"] = l_title
	l_head.add_child(l_title)

	l_head.add_child(_LiveStatDot.new())

	_stats_lbl = CrooksTheme.make_label(L10n.pick("在线 0 · 牌桌 0", "Online 0 · Tables 0"), 12, CrooksTheme.ASH_MUTED, false, true)
	_stats_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_head.add_child(_stats_lbl)

	var head_sp := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l_head.add_child(head_sp)

	_refresh_btn = CrooksTheme.make_ghost_button(L10n.pick("刷新", "Refresh"), 13, Vector2(78, 32), CrooksTheme.BRASS_GOLD)
	_refresh_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_emit_refresh()
	)
	l_head.add_child(_refresh_btn)

	var top_rule := ColorRect.new()
	top_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(top_rule)

	# Scrollable Room List + Clean Empty State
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

	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var crest_img := TextureRect.new()
		crest_img.texture = crest_tex
		crest_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest_img.custom_minimum_size = Vector2(56, 56)
		crest_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crest_img.modulate = Color(1.0, 0.93, 0.80, 0.72)
		crest_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ev.add_child(crest_img)

	var e_title := _make_comic_title(L10n.pick("暂无公开牌桌", "No Public Tables"), 19, CrooksTheme.BRASS_HOT, 3)
	e_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_i18n_refs["empty_title"] = e_title
	ev.add_child(e_title)

	var e_sub := CrooksTheme.make_label(L10n.pick("点击上方「开设牌桌」开局，或输入好友 6 位房码直接入座", "Click CREATE TABLE above, or enter a friend's 6-character room code."), 13, CrooksTheme.ASH_MUTED, false, false)
	e_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_i18n_refs["empty_sub"] = e_sub
	ev.add_child(e_sub)

func _build_footer() -> void:
	var footer := HBoxContainer.new()
	footer.custom_minimum_size = Vector2(0, 24)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 10)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(footer)

	_feedback_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BLOOD_DANGER, false, true)
	_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback_lbl.clip_text = true
	footer.add_child(_feedback_lbl)

	_lan_link_btn = Button.new()
	_lan_link_btn.text = L10n.pick("局域网直连 ▸", "LAN Direct ▸")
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
	_lan_link_btn.add_theme_color_override("font_color", Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72))
	_lan_link_btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	_lan_link_btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	_lan_link_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		lan_fallback_requested.emit()
	)
	footer.add_child(_lan_link_btn)

func _compact_input_padding(le: LineEdit, pad_v := 4.0) -> void:
	for st in ["normal", "focus", "read_only"]:
		var existing := le.get_theme_stylebox(st)
		if existing != null:
			var dup := existing.duplicate() as StyleBox
			if dup != null:
				dup.content_margin_top = pad_v
				dup.content_margin_bottom = pad_v
				le.add_theme_stylebox_override(st, dup)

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

func _set_create_opts_open(open: bool, play_sfx: bool) -> void:
	_create_opts_open = open
	if play_sfx:
		ui_sfx.emit("click")
	if _create_opts_panel != null:
		_create_opts_panel.visible = open
	if _opts_toggle_btn != null:
		_opts_toggle_btn.text = L10n.pick("收起设置 ▴", "Hide Opts ▴") if open else L10n.pick("建房设置 ▾", "Options ▾")

func _set_join_pwd_visible(show_bar: bool) -> void:
	if _join_pwd_bar != null:
		_join_pwd_bar.visible = show_bar

func _set_create_visibility(is_public: bool, play_sfx: bool) -> void:
	_create_is_public = is_public
	if play_sfx:
		ui_sfx.emit("click")
	_style_pill_toggle(_vis_public_btn, is_public)
	_style_pill_toggle(_vis_private_btn, not is_public)

func _set_create_preset(preset_id: String, play_sfx: bool) -> void:
	if preset_id != "standard" and preset_id != "blitz" and preset_id != "chaos":
		return
	_create_preset = preset_id
	if play_sfx:
		ui_sfx.emit("click")
	for raw_k in _create_preset_btns.keys():
		var k: String = str(raw_k)
		var pb: Button = _create_preset_btns[k]
		_style_pill_toggle(pb, k == _create_preset)

func _update_responsive_shell() -> void:
	if _center_shell == null:
		return
	var vw: float = size.x
	if vw <= 10.0:
		vw = get_viewport_rect().size.x
	var target_w := clampf(vw - 120.0, 760.0, 920.0)
	_center_shell.custom_minimum_size.x = target_w

func _emit_refresh() -> void:
	refresh_rooms_requested.emit({"status": "all", "preset": "all", "q": ""})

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
		set_error(L10n.pick("请输入完整的 6 位房间码", "Enter a valid 6-character room code."))
		_code_edit.grab_focus()
		return
	set_error("")
	var pwd := _join_pwd_edit.text if (_join_pwd_bar != null and _join_pwd_bar.visible) else ""
	join_by_code_requested.emit(clean_code, pwd)

func _on_create_pressed() -> void:
	if _busy:
		return
	ui_sfx.emit("confirm")
	var rname := _room_name_edit.text.strip_edges() if _room_name_edit != null else ""
	if rname.is_empty():
		var nick := str(_user.get("nickname", L10n.pick("老千", "Crook"))).strip_edges()
		var n := nick if not nick.is_empty() else L10n.pick("老千", "Crook")
		rname = L10n.pick("%s的牌桌", "%s's Table", [n])
	set_error("")
	create_room_requested.emit({
		"name": rname,
		"is_public": _create_is_public,
		"password": _create_pwd_edit.text if _create_pwd_edit != null else "",
		"preset": _create_preset,
	})

func _make_room_row_style(hovered: bool, dim: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if hovered and not dim:
		sb.bg_color = Color(0.24, 0.115, 0.145, 0.96)
		sb.border_color = CrooksTheme.BRASS_GOLD
		sb.shadow_color = Color(CrooksTheme.BRASS_GOLD.r * 0.30, CrooksTheme.BRASS_GOLD.g * 0.20, 0.08, 0.42)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.bg_color = Color(0.115, 0.090, 0.100, 0.68) if dim else Color(0.148, 0.108, 0.122, 0.94)
		sb.border_color = Color(0.055, 0.032, 0.038, 1.0)
		sb.shadow_color = Color(0.03, 0.015, 0.018, 0.50)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb

func _make_room_row_card(room: Dictionary) -> PanelContainer:
	var code: String = str(room.get("code", "")).strip_edges().to_upper()
	var rname: String = str(room.get("name", L10n.pick("酒馆牌桌", "Tavern Table"))).strip_edges()
	if rname.is_empty():
		rname = L10n.pick("酒馆牌桌", "Tavern Table")
	var host_nick: String = str(room.get("host_nickname", L10n.pick("神秘房主", "Mystery Host"))).strip_edges()
	var preset: String = str(room.get("preset", "standard"))
	var preset_lbl: String = _preset_label(preset)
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

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info)

	var name_lbl := CrooksTheme.make_label(rname, 16, CrooksTheme.BRASS_HOT if can_join else CrooksTheme.ASH_MUTED, false, true)
	name_lbl.clip_text = true
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(name_lbl)

	var sub_lbl := CrooksTheme.make_label(L10n.pick("房主 · %s", "Host · %s", [host_nick]), 12, CrooksTheme.ASH_MUTED, false, false)
	sub_lbl.clip_text = true
	info.add_child(sub_lbl)

	var badge_accent := CrooksTheme.BRASS_GOLD
	if preset == "blitz":
		badge_accent = CRIMSON_BADGE
	elif preset == "chaos":
		badge_accent = CrooksTheme.BLOOD_DANGER
	var p_pill := CrooksTheme.make_gold_pill_badge(preset_lbl, badge_accent, false)
	p_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(p_pill)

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

	if has_pwd:
		var lock_ic := _LockGlyph.new()
		lock_ic.tooltip_text = L10n.pick("需要房间密码", "Password protected")
		hbox.add_child(lock_ic)

	var join_txt := L10n.pick("入座", "Join") if can_join else (L10n.pick("满员", "Full") if pcount >= max_p else L10n.pick("局中", "Live"))
	var join_btn := CrooksTheme.make_ghost_button(join_txt, 13, Vector2(72, 32), CrooksTheme.BRASS_GOLD if can_join else CrooksTheme.ASH_MUTED)
	join_btn.disabled = (not can_join) or _busy
	var cap_code: String = code
	var cap_pwd: bool = has_pwd
	join_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		if cap_pwd:
			_code_edit.text = CrooksTheme.format_room_code(cap_code)
			_join_pwd_edit.text = ""
			_set_join_pwd_visible(true)
			_join_pwd_edit.grab_focus()
			set_error("")
		else:
			_set_join_pwd_visible(false)
			set_error("")
			join_by_code_requested.emit(cap_code, "")
	)
	hbox.add_child(join_btn)

	return row

# --- Public API ---

func show_screen(animate := true) -> void:
	_update_responsive_shell()
	_set_join_pwd_visible(false)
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
			_room_name_edit.text = L10n.pick("%s的牌桌", "%s's Table", [nick])

func set_rooms(rooms: Array, stats: Dictionary) -> void:
	_rooms = rooms.duplicate(true)
	_last_stats = stats.duplicate(true)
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
	_stats_lbl.text = L10n.pick("在线 %d · 牌桌 %d", "Online %d · Tables %d", [online_users, active_rooms])

func set_busy(busy: bool, msg: String = "") -> void:
	_busy = busy
	if _create_cta_btn == null:
		return
	_refresh_btn.disabled = busy
	_join_code_btn.disabled = busy
	_create_cta_btn.disabled = busy
	_opts_toggle_btn.disabled = busy
	_paste_btn.disabled = busy
	_code_edit.editable = not busy
	if _join_pwd_edit != null:
		_join_pwd_edit.editable = not busy
	if _room_name_edit != null:
		_room_name_edit.editable = not busy
	if _create_pwd_edit != null:
		_create_pwd_edit.editable = not busy
	if busy:
		var trimmed := msg.strip_edges()
		_feedback_lbl.text = trimmed if not trimmed.is_empty() else L10n.pick("正在联络酒馆…", "Contacting tavern…")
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
	if not trimmed.is_empty() and (trimmed.contains("密码") or trimmed.to_lower().contains("password")):
		_set_join_pwd_visible(true)
		if _join_pwd_edit != null:
			_join_pwd_edit.grab_focus()

func refresh_locale() -> void:
	if _back_btn != null:
		_back_btn.text = L10n.pick("← 返回", "← Back")
	if _i18n_refs.get("top_title") is Label:
		(_i18n_refs["top_title"] as Label).text = L10n.pick("联机酒馆", "ONLINE LOUNGE")
	if _create_cta_btn != null:
		_create_cta_btn.text = L10n.pick("开设牌桌", "CREATE TABLE")
	if _opts_toggle_btn != null:
		_opts_toggle_btn.text = L10n.pick("收起设置 ▴", "Hide Opts ▴") if _create_opts_open else L10n.pick("建房设置 ▾", "Options ▾")
	if _i18n_refs.get("code_lbl") is Label:
		(_i18n_refs["code_lbl"] as Label).text = L10n.pick("房码入座", "Room Code")
	if _code_edit != null:
		_code_edit.placeholder_text = L10n.pick("输入6位房码", "6-char code")
	if _paste_btn != null:
		_paste_btn.text = L10n.pick("粘贴", "Paste")
	if _join_code_btn != null:
		_join_code_btn.text = L10n.pick("加入", "Join")
	if _i18n_refs.get("rname_lbl") is Label:
		(_i18n_refs["rname_lbl"] as Label).text = L10n.pick("牌桌名", "Table")
	if _room_name_edit != null:
		_room_name_edit.placeholder_text = L10n.pick("输入牌桌名称", "Table name")
		if not _room_name_user_edited:
			var nick := str(_user.get("nickname", _user.get("username", ""))).strip_edges()
			if nick.is_empty():
				_room_name_edit.text = L10n.pick("老千的牌桌", "Crook's Table")
			else:
				_room_name_edit.text = L10n.pick("%s的牌桌", "%s's Table", [nick])
	if _i18n_refs.get("vis_lbl") is Label:
		(_i18n_refs["vis_lbl"] as Label).text = L10n.pick("权限", "Access")
	if _vis_public_btn != null:
		_vis_public_btn.text = L10n.pick("公开", "Public")
	if _vis_private_btn != null:
		_vis_private_btn.text = L10n.pick("私密", "Private")
	if _create_pwd_edit != null:
		_create_pwd_edit.placeholder_text = L10n.pick("密码（选填）", "Password (opt.)")
	if _i18n_refs.get("preset_lbl") is Label:
		(_i18n_refs["preset_lbl"] as Label).text = L10n.pick("玩法", "Mode")
	for pid in _create_preset_btns.keys():
		(_create_preset_btns[pid] as Button).text = _preset_label(str(pid))
	if _i18n_refs.get("opts_hint") is Label:
		(_i18n_refs["opts_hint"] as Label).text = L10n.pick("（入座后也可随时调整规则）", "(Rules can also be edited in lobby)")
	if _i18n_refs.get("pwd_cap") is Label:
		(_i18n_refs["pwd_cap"] as Label).text = L10n.pick("该牌桌设有密码", "Password Required")
	if _join_pwd_edit != null:
		_join_pwd_edit.placeholder_text = L10n.pick("输入房间密码后按回车加入", "Enter password & press Enter")
	if _i18n_refs.get("pwd_ok") is Button:
		(_i18n_refs["pwd_ok"] as Button).text = L10n.pick("验证入座", "Join Table")
	if _join_pwd_cancel_btn != null:
		_join_pwd_cancel_btn.text = L10n.t("common.cancel")
	if _i18n_refs.get("pub_title") is Label:
		(_i18n_refs["pub_title"] as Label).text = L10n.pick("公开牌桌", "PUBLIC TABLES")
	if _refresh_btn != null:
		_refresh_btn.text = L10n.pick("刷新", "Refresh")
	if _i18n_refs.get("empty_title") is Label:
		(_i18n_refs["empty_title"] as Label).text = L10n.pick("暂无公开牌桌", "No Public Tables")
	if _i18n_refs.get("empty_sub") is Label:
		(_i18n_refs["empty_sub"] as Label).text = L10n.pick("点击上方「开设牌桌」开局，或输入好友 6 位房码直接入座", "Click CREATE TABLE above, or enter a friend's 6-character room code.")
	if _lan_link_btn != null:
		_lan_link_btn.text = L10n.pick("局域网直连 ▸", "LAN Direct ▸")
	set_rooms(_rooms, _last_stats)
