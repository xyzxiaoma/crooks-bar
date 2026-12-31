class_name RentOverlay
extends Control

## Minimalist Frameless 1920s Noir Rent Night Overlay for Crook's Bar.
## Anchored strictly to the bottom edge with upward auto-fit (`GROW_DIRECTION_BEGIN`,
## 32px bottom safe margin) so all 4 player rows + header + CTA ALWAYS fit inside
## 1280x720, 1600x900, and 1920x1080 with zero bottom clipping while keeping the
## 3D Landlord Owl 100% unobstructed above.
## Supports multiplayer host-only advance permission (`set_advance_permission`) so
## non-host clients see a restrained waiting indicator instead of a rejected button.

signal advance_requested

const BOTTOM_SAFE_MARGIN := 32.0

var _dock: VBoxContainer
var _title_lbl: Label
var _rent_num_lbl: Label
var _rows_box: VBoxContainer
var _status_lbl: Label
var _cta_btn: Button
var _wait_pill: PanelContainer
var _wait_diamond: CrooksTheme.ArtDecoDiamond
var _wait_lbl: Label

var _can_advance := true
var _wait_hint := ""
var _last_night := 1
var _last_rent := 600
var _last_human_paid := true
var _last_has_defaulters := false
var _last_outcomes: Array = []

var _row_tweens: Array[Tween] = []
var _fade_tw: Tween = null
var _wait_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _build_ui() -> void:
	# Soft bottom noir curtain so the 3D Landlord Owl stays 100% visible above
	var fade := TextureRect.new()
	fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	fade.offset_top = -340
	fade.offset_bottom = 0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.56),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.96),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.34, 0.72, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	gtex.width = 16
	gtex.height = 128
	fade.texture = gtex
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(fade)

	# Bottom-anchored upward-growing VBoxContainer: bottom edge is ALWAYS viewport_h - 32px!
	_dock = VBoxContainer.new()
	_dock.anchor_left = 0.5
	_dock.anchor_right = 0.5
	_dock.anchor_top = 1.0
	_dock.anchor_bottom = 1.0
	_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock.offset_left = -336
	_dock.offset_right = 336
	_dock.offset_top = -BOTTOM_SAFE_MARGIN
	_dock.offset_bottom = -BOTTOM_SAFE_MARGIN
	_dock.alignment = BoxContainer.ALIGNMENT_END
	_dock.add_theme_constant_override("separation", 8)
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock)

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d_l := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(9, 9))
	d_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_lbl = CrooksTheme.make_label("", 22, CrooksTheme.BRASS_HOT, false, true)
	_rent_num_lbl = CrooksTheme.make_label("", 24, CrooksTheme.BRASS_GOLD, true, true)
	var d_r := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(9, 9))
	d_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(d_l)
	head.add_child(_title_lbl)
	head.add_child(_rent_num_lbl)
	head.add_child(d_r)
	_dock.add_child(head)

	# Frameless 4-row showdown table (populated when outcomes array is supplied)
	_rows_box = VBoxContainer.new()
	_rows_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_rows_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rows_box.add_theme_constant_override("separation", 0)
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_box.visible = false
	_dock.add_child(_rows_box)

	# Single-line fallback when outcomes is empty
	_status_lbl = CrooksTheme.make_label("", 17, CrooksTheme.FELT_SAFE, false, true)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dock.add_child(_status_lbl)

	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.add_theme_constant_override("separation", 12)
	cta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(cta_row)

	# Sleek minimalist noir CTA with inline SPACE keycap hint (host / solo only)
	_cta_btn = CrooksTheme.make_noir_button(L10n.pick("进入下一夜", "Next Night"), 16, Vector2(246, 42), CrooksTheme.BRASS_GOLD, "SPACE")
	_cta_btn.pressed.connect(func() -> void:
		if _can_advance:
			advance_requested.emit()
	)
	cta_row.add_child(_cta_btn)

	# Restrained client waiting pill (shown when _can_advance == false)
	_wait_pill = PanelContainer.new()
	_wait_pill.visible = false
	_wait_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(20.0, 9.0, CrooksTheme.BRASS_DIM, 0.80))
	var wait_row := HBoxContainer.new()
	wait_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wait_row.add_theme_constant_override("separation", 10)
	wait_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_diamond = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(9, 9))
	_wait_diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wait_lbl = CrooksTheme.make_label(_wait_hint, 15, CrooksTheme.ASH_MUTED, false, true)
	_wait_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wait_row.add_child(_wait_diamond)
	wait_row.add_child(_wait_lbl)
	_wait_pill.add_child(wait_row)
	cta_row.add_child(_wait_pill)

	_apply_advance_permission()

func _clear_row_tweens() -> void:
	for tw in _row_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_row_tweens.clear()

func _clear_fade_tween() -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()

func _clear_wait_tween() -> void:
	if _wait_tw != null and _wait_tw.is_valid():
		_wait_tw.kill()
	_wait_tw = null

func _apply_advance_permission() -> void:
	_clear_wait_tween()
	if _cta_btn == null or _wait_pill == null:
		return
	_cta_btn.visible = _can_advance
	_cta_btn.disabled = not _can_advance
	_wait_pill.visible = not _can_advance
	_wait_lbl.text = _wait_hint if not _wait_hint.strip_edges().is_empty() else L10n.pick("等待房主推进下一夜…", "Waiting for host to advance…")
	if not _can_advance and visible and is_inside_tree():
		_wait_diamond.modulate.a = 1.0
		_wait_tw = create_tween().set_loops()
		_wait_tw.tween_property(_wait_diamond, "modulate:a", 0.32, 0.85).set_trans(Tween.TRANS_SINE)
		_wait_tw.tween_property(_wait_diamond, "modulate:a", 1.0, 0.85).set_trans(Tween.TRANS_SINE)
	elif _wait_diamond != null:
		_wait_diamond.modulate.a = 1.0

func set_advance_permission(can_advance: bool, wait_hint: String = "") -> void:
	_can_advance = can_advance
	_wait_hint = wait_hint.strip_edges()
	_apply_advance_permission()
	if visible and _can_advance and _cta_btn != null and is_inside_tree():
		_cta_btn.grab_focus()

func _build_showdown_rows(outcomes: Array, animate: bool) -> void:
	_clear_row_tweens()
	for ch in _rows_box.get_children():
		_rows_box.remove_child(ch)
		ch.queue_free()

	if outcomes.is_empty():
		_rows_box.visible = false
		return

	_rows_box.visible = true
	var row_w := 636.0
	var top_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, row_w, 1.0, true, true, 0.65)
	top_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rows_box.add_child(top_rule)

	var max_rows := mini(outcomes.size(), 4)
	for i in range(max_rows):
		var o: Dictionary = outcomes[i]
		var pname: String = str(o.get("name", ""))
		var is_human: bool = bool(o.get("is_human", false))
		var paid: bool = bool(o.get("paid", true))
		var amount: int = int(o.get("amount", 0))
		var chips_left: int = int(o.get("chips_left", 0))
		var odds: String = str(o.get("odds", "1/6"))

		if is_human and not pname.contains("你") and not pname.contains("You"):
			pname = L10n.pick("%s (你)", "%s (You)", [pname])

		var slot := Control.new()
		slot.custom_minimum_size = Vector2(row_w, 36.0)
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var inner := Control.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(inner)

		var bg_col := CrooksTheme.BLOOD_DARK if not paid else (CrooksTheme.WOOD_DARK if is_human else CrooksTheme.INK_DEEP)
		var bg := CrooksTheme.make_fading_bar_bg(bg_col, 0.62 if not paid else (0.58 if is_human else 0.44))
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.add_child(bg)

		var hbox := HBoxContainer.new()
		hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 16)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(hbox)

		# Left column: Player name
		var name_lbl := CrooksTheme.make_label(pname, 16, CrooksTheme.BRASS_HOT if is_human else CrooksTheme.PARCHMENT, false, true)
		name_lbl.custom_minimum_size = Vector2(170, 32)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		hbox.add_child(name_lbl)

		# Center column: Balance or Roulette odds
		var mid_row := HBoxContainer.new()
		mid_row.custom_minimum_size = Vector2(180, 32)
		mid_row.alignment = BoxContainer.ALIGNMENT_CENTER
		mid_row.add_theme_constant_override("separation", 6)
		mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if paid:
			var bal_cap := CrooksTheme.make_label(L10n.pick("余额", "Left"), 13, CrooksTheme.ASH_MUTED, false, false)
			bal_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var bal_val := CrooksTheme.make_label(CrooksTheme.format_dollars(chips_left), 15, CrooksTheme.PARCHMENT, true, true)
			bal_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			mid_row.add_child(bal_cap)
			mid_row.add_child(bal_val)
		else:
			var zero_cap := CrooksTheme.make_label(L10n.pick("清零 · 轮盘", "Wiped · Odds"), 13, CrooksTheme.ASH_MUTED, false, false)
			zero_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var odds_val := CrooksTheme.make_label(odds, 15, CrooksTheme.BLOOD_DANGER, true, true)
			odds_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			mid_row.add_child(zero_cap)
			mid_row.add_child(odds_val)
		hbox.add_child(mid_row)

		# Right column: Minimalist verdict badge (Paid emerald vs Defaulted crimson)
		var status_wrap := HBoxContainer.new()
		status_wrap.custom_minimum_size = Vector2(188, 32)
		status_wrap.alignment = BoxContainer.ALIGNMENT_BEGIN
		status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var seal_pill := PanelContainer.new()
		seal_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(
			CrooksTheme.FELT_SAFE if paid else CrooksTheme.BLOOD_DANGER
		))
		var seal_row := HBoxContainer.new()
		seal_row.alignment = BoxContainer.ALIGNMENT_CENTER
		seal_row.add_theme_constant_override("separation", 6)
		seal_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if paid:
			var p_cap := CrooksTheme.make_label(L10n.pick("结清", "Paid"), 13, CrooksTheme.FELT_SAFE, false, true)
			p_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var p_num := CrooksTheme.make_label(CrooksTheme.format_dollars(amount), 14, CrooksTheme.PARCHMENT, true, true)
			p_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			seal_row.add_child(p_cap)
			seal_row.add_child(p_num)
		else:
			var d_cap := CrooksTheme.make_label(L10n.pick("欠租 · 扣扳机", "Short · Trigger"), 13, CrooksTheme.PARCHMENT, false, true)
			d_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			seal_row.add_child(d_cap)
		seal_pill.add_child(seal_row)
		status_wrap.add_child(seal_pill)
		hbox.add_child(status_wrap)

		_rows_box.add_child(slot)

		var line_col := CrooksTheme.BLOOD_DANGER if not paid else CrooksTheme.BRASS_DIM
		var div := CrooksTheme.make_fading_rule(line_col, row_w, 1.0, true, true, 0.50)
		div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_rows_box.add_child(div)

		if animate and is_inside_tree():
			inner.modulate.a = 0.0
			inner.position.x = -12.0
			var tw := inner.create_tween().set_parallel(true)
			var delay := 0.04 + float(i) * 0.06
			tw.tween_property(inner, "modulate:a", 1.0, 0.20).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(inner, "position:x", 0.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_row_tweens.append(tw)

func show_rent(night: int, rent_amount: int, human_paid: bool, has_defaulters: bool, animate := true, outcomes: Array = []) -> void:
	_last_night = night
	_last_rent = rent_amount
	_last_human_paid = human_paid
	_last_has_defaulters = has_defaulters
	_last_outcomes = outcomes.duplicate(true)
	_clear_fade_tween()
	_title_lbl.text = L10n.pick("第 %s 夜  ·  房东收租", "NIGHT %s  ·  RENT COLLECTION", [CrooksTheme.to_roman(night)])
	_rent_num_lbl.text = CrooksTheme.format_dollars(rent_amount)

	_build_showdown_rows(outcomes, animate)
	_status_lbl.visible = outcomes.is_empty()
	if outcomes.is_empty():
		if human_paid:
			_status_lbl.text = L10n.pick("你已结清房租 %s", "You paid %s rent", [CrooksTheme.format_dollars(rent_amount)])
			_status_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		else:
			_status_lbl.text = L10n.pick("筹码不足！余额清零并扣动扳机", "Short on rent! Wiped clean & forced to pull the trigger")
			_status_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)

	var accent := CrooksTheme.BLOOD_DANGER if has_defaulters else CrooksTheme.BRASS_GOLD
	var cta_txt := L10n.pick("接受审判", "Face Judgment") if has_defaulters else L10n.pick("进入第 %s 夜", "Enter Night %s", [CrooksTheme.to_roman(night + 1)])
	CrooksTheme.set_noir_button_text(_cta_btn, cta_txt)
	_cta_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", accent))
	_cta_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent))
	_cta_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent))
	_cta_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent))

	# Keep _dock strictly bottom-anchored without mutating position.y!
	visible = true
	_apply_advance_permission()
	if animate and is_inside_tree():
		modulate.a = 0.0
		_fade_tw = create_tween()
		_fade_tw.tween_property(self, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0
	if _can_advance and is_inside_tree():
		_cta_btn.grab_focus()

func hide_overlay(animate := true) -> void:
	_clear_row_tweens()
	_clear_fade_tween()
	_clear_wait_tween()
	if animate and visible and is_inside_tree():
		_fade_tw = create_tween()
		_fade_tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tw.tween_callback(func() -> void: visible = false)
	else:
		visible = false

func refresh_locale() -> void:
	if visible:
		show_rent(_last_night, _last_rent, _last_human_paid, _last_has_defaulters, false, _last_outcomes)
	else:
		_apply_advance_permission()
