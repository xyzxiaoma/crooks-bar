extends Node

## Main controller for Crook's Bar (Godot 4).
## Art-directed commercial Steam game UI:
## - Bundled vintage Chinese/English serif display font (ZCOOLXiaoWei)
## - Hand-painted brass & mahogany StyleBoxTexture buttons & ledger panels (ZERO flat black boxes!)
## - Pure borderless typographic Steam Title Menu over soft left atmospheric vignette
## - Tactile brass-framed portrait selector medallions
## - Clean diegetic 3D floating opponent info + illustrated 3D tarot cheat cards on table
## - ZERO developer [A]/[D]/[E] bracket spam!

var core := GameCore.new()
var world := TavernWorld.new()
var sfx := SfxSynth.new()
var game_font: Font

var selected_char_idx := 3  # Deadpan Shiba
var draft_price := 450
var draft_use_swap := false
var last_event_id := 0
var ai_cooldown := 0.0
var reveal_cooldown := 0.0
var buyer_timer := 0.0
var show_rules := false
var subtitle_timer := 0.0

var ui_layer := CanvasLayer.new()
var title_root := Control.new()
var hud_root := Control.new()

var title_char_name := Label.new()
var title_char_quote := Label.new()
var roster_buttons: Array[Button] = []

var top_night_lbl := Label.new()
var top_rent_lbl := Label.new()
var self_portrait := TextureRect.new()
var self_name_lbl := Label.new()
var self_stats_lbl := Label.new()
var subtitle_lbl := Label.new()
var hover_lbl := Label.new()

var action_dock := VBoxContainer.new()
var action_header := Label.new()
var action_row := HBoxContainer.new()
var action_hint := Label.new()

var overlay_backdrop := ColorRect.new()
var overlay_panel := PanelContainer.new()
var overlay_vbox := VBoxContainer.new()

func _ready() -> void:
	game_font = UiAssets.get_game_font()
	add_child(world)
	add_child(sfx)
	add_child(ui_layer)
	world.interact_clicked.connect(_on_3d_interact)

	_build_title_ui()
	_build_hud_ui()
	_enter_title_screen()

func _make_label(text: String, size: int, col: Color = Color(0.95, 0.89, 0.76)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", game_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.95))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.85))
	return l

## Pure borderless Steam Title Menu item (ZERO ugly black rectangle boxes!)
func _make_title_menu_btn(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", 34 if primary else 26)
	b.add_theme_color_override("font_color", Color(0.99, 0.85, 0.48) if primary else Color(0.90, 0.84, 0.72))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.65))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.80, 0.32))
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 0.95))
	b.add_theme_constant_override("outline_size", 5)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.86, 0.66, 0.25, 0.14)
	hov.border_color = Color(0.98, 0.82, 0.40)
	hov.border_width_left = 4
	hov.content_margin_left = 14
	hov.content_margin_right = 24
	hov.content_margin_top = 4
	hov.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	return b

## Hand-painted brass & carved mahogany game button (StyleBoxTexture!)
func _make_painted_btn(text: String, tint: Color = Color(1.0, 1.0, 1.0), font_sz := 20, pad_h := 28.0, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 54.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.99, 0.92, 0.74))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.84))
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.48, 0.40, 0.7))
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 0.95))
	b.add_theme_constant_override("outline_size", 4)
	var norm := UiAssets.make_brass_button_style(tint, pad_h, 13.0)
	var hov := UiAssets.make_brass_button_style(tint * Color(1.18, 1.14, 1.06), pad_h, 13.0)
	var dis := UiAssets.make_brass_button_style(tint * Color(0.55, 0.52, 0.50, 0.75), pad_h, 13.0)
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("disabled", dis)
	return b

func _make_subtle_link_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color(0.84, 0.76, 0.64, 0.9))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.52))
	b.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.95))
	b.add_theme_constant_override("outline_size", 3)
	return b

func _build_title_ui() -> void:
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(title_root)

	# Soft theatrical left-edge dark gradient veil (keeps menu super legible without obscuring the 3D table!)
	var veil := TextureRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.04, 0.02, 0.01, 0.90), Color(0.04, 0.02, 0.01, 0.52), Color(0.04, 0.02, 0.01, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.56])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	veil.texture = gtex
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_root.add_child(veil)

	# Left Title Column: Floating Cropped Wooden Signboard + Clean Typographic Steam Menu
	var left := VBoxContainer.new()
	left.position = Vector2(54, 34)
	left.add_theme_constant_override("separation", 10)
	title_root.add_child(left)

	var logo_tex := UiAssets.load_cutout_texture("res://assets/branding/logo-bilingual-sign.jpg", 0.075)
	if logo_tex != null:
		var tr := TextureRect.new()
		tr.texture = logo_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(310, 210)
		left.add_child(tr)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	left.add_child(spacer)

	var btn_play := _make_title_menu_btn("◆  开始牌局", true)
	btn_play.pressed.connect(_start_new_match)
	left.add_child(btn_play)

	var btn_rules := _make_title_menu_btn("    酒馆法则")
	btn_rules.pressed.connect(func():
		show_rules = not show_rules
		_refresh_overlay()
	)
	left.add_child(btn_rules)

	var btn_quit := _make_title_menu_btn("    离开酒馆")
	btn_quit.pressed.connect(func(): get_tree().quit())
	left.add_child(btn_quit)

	# Bottom-Left Tactile Character Portrait Selector Medallions
	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_box.offset_left = 54
	bottom_box.offset_right = 560
	bottom_box.offset_top = -188
	bottom_box.offset_bottom = -28
	bottom_box.add_theme_constant_override("separation", 8)
	title_root.add_child(bottom_box)

	title_char_name = _make_label("", 22, Color(0.99, 0.85, 0.48))
	title_char_quote = _make_label("", 15, Color(0.84, 0.77, 0.66))
	bottom_box.add_child(title_char_name)
	bottom_box.add_child(title_char_quote)

	var roster_row := HBoxContainer.new()
	roster_row.add_theme_constant_override("separation", 12)
	bottom_box.add_child(roster_row)

	roster_buttons.clear()
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(76, 94)
		var ptex := load(prof["portrait"]) as Texture2D
		if ptex != null:
			var img := TextureRect.new()
			img.texture = ptex
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			img.set_anchors_preset(Control.PRESET_FULL_RECT)
			img.offset_left = 3
			img.offset_right = -3
			img.offset_top = 3
			img.offset_bottom = -3
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(img)
		var idx := i
		b.pressed.connect(func():
			selected_char_idx = idx
			sfx.play("slide")
			_preview_selected_character()
		)
		roster_row.add_child(b)
		roster_buttons.append(b)

func _build_hud_ui() -> void:
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Top-Left: Pure Atmospheric Serif Night & Rent Display (Zero Boxes!)
	var tl := VBoxContainer.new()
	tl.position = Vector2(32, 22)
	tl.add_theme_constant_override("separation", 2)
	top_night_lbl = _make_label("", 24, Color(0.98, 0.86, 0.54))
	top_rent_lbl = _make_label("", 17, Color(0.86, 0.78, 0.66))
	tl.add_child(top_night_lbl)
	tl.add_child(top_rent_lbl)
	hud_root.add_child(tl)

	# Top-Right: Clean Subtle Text Links (Zero Debug Brackets!)
	var tr_bar := HBoxContainer.new()
	tr_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_bar.offset_left = -280
	tr_bar.offset_right = -28
	tr_bar.offset_top = 20
	tr_bar.offset_bottom = 52
	tr_bar.alignment = BoxContainer.ALIGNMENT_END
	tr_bar.add_theme_constant_override("separation", 14)
	var b_mute := _make_subtle_link_btn("音效")
	b_mute.pressed.connect(func():
		sfx.muted = not sfx.muted
		b_mute.text = "静音" if sfx.muted else "音效"
	)
	var b_rules := _make_subtle_link_btn("法则")
	b_rules.pressed.connect(func():
		show_rules = not show_rules
		_refresh_overlay()
	)
	var b_exit := _make_subtle_link_btn("菜单")
	b_exit.pressed.connect(_enter_title_screen)
	tr_bar.add_child(b_mute)
	tr_bar.add_child(b_rules)
	tr_bar.add_child(b_exit)
	hud_root.add_child(tr_bar)

	# Bottom-Left: Your Character Brass Portrait Medallion + Chips & 6-Chamber Dots
	var bl := HBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 28
	bl.offset_right = 340
	bl.offset_top = -92
	bl.offset_bottom = -22
	bl.add_theme_constant_override("separation", 12)
	hud_root.add_child(bl)

	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.08, 0.05, 0.03)
	fsb.border_color = Color(0.86, 0.66, 0.28)
	fsb.set_border_width_all(2)
	fsb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", fsb)
	frame.custom_minimum_size = Vector2(58, 68)
	self_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	self_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(self_portrait)
	bl.add_child(frame)

	var bl_txt := VBoxContainer.new()
	bl_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	bl_txt.add_theme_constant_override("separation", 2)
	self_name_lbl = _make_label("", 20, Color(0.98, 0.88, 0.58))
	self_stats_lbl = _make_label("", 18, Color(0.94, 0.88, 0.76))
	bl_txt.add_child(self_name_lbl)
	bl_txt.add_child(self_stats_lbl)
	bl.add_child(bl_txt)

	# 3D Raycast Hover Prompt
	hover_lbl = _make_label("", 18, Color(1.0, 0.88, 0.48))
	hover_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hover_lbl.offset_left = -280
	hover_lbl.offset_right = 280
	hover_lbl.offset_top = -188
	hover_lbl.offset_bottom = -156
	hud_root.add_child(hover_lbl)

	# Clean Cinema Subtitle
	subtitle_lbl = _make_label("", 19, Color(0.96, 0.90, 0.78))
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_lbl.offset_left = -440
	subtitle_lbl.offset_right = 440
	subtitle_lbl.offset_top = -150
	subtitle_lbl.offset_bottom = -116
	hud_root.add_child(subtitle_lbl)

	# Bottom-Center Action Dock (Hand-Painted Brass Buttons — ONLY visible on your turn!)
	action_dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	action_dock.offset_left = -320
	action_dock.offset_right = 320
	action_dock.offset_top = -126
	action_dock.offset_bottom = -14
	action_dock.alignment = BoxContainer.ALIGNMENT_CENTER
	action_dock.add_theme_constant_override("separation", 6)

	action_header = _make_label("", 21, Color(0.99, 0.86, 0.48))
	action_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_dock.add_child(action_header)

	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 12)
	action_dock.add_child(action_row)

	action_hint = _make_label("", 13, Color(0.76, 0.68, 0.56, 0.82))
	action_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_dock.add_child(action_hint)
	hud_root.add_child(action_dock)

	# Hand-Painted Vintage Tavern Ledger Overlay (Rent Night / Rules / Victory)
	overlay_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_backdrop.color = Color(0.03, 0.02, 0.01, 0.74)
	overlay_backdrop.visible = false
	ui_layer.add_child(overlay_backdrop)

	overlay_panel.add_theme_stylebox_override("panel", UiAssets.make_ledger_panel_style())
	overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	overlay_panel.offset_left = -310
	overlay_panel.offset_right = 310
	overlay_panel.offset_top = -220
	overlay_panel.offset_bottom = 220
	overlay_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_vbox.add_theme_constant_override("separation", 14)
	overlay_panel.add_child(overlay_vbox)
	overlay_backdrop.add_child(overlay_panel)

func _enter_title_screen() -> void:
	world.is_title_mode = true
	title_root.visible = true
	hud_root.visible = false
	show_rules = false
	overlay_backdrop.visible = false
	_preview_selected_character()

func _preview_selected_character() -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var prof: Dictionary = GameCore.CHARACTERS[cid]
	title_char_name.text = "%s  ·  %s" % [prof["title"], prof["species"]]
	title_char_quote.text = prof["tagline"]

	for i in range(roster_buttons.size()):
		var sb := StyleBoxFlat.new()
		var sel := (i == selected_char_idx)
		sb.bg_color = Color(0.10, 0.06, 0.03)
		sb.border_color = Color(1.0, 0.84, 0.36) if sel else Color(0.45, 0.34, 0.18, 0.65)
		sb.set_border_width_all(3 if sel else 1)
		roster_buttons[i].add_theme_stylebox_override("normal", sb)
		roster_buttons[i].add_theme_stylebox_override("hover", sb)

	core.start_game(cid, 1001)
	core.phase = "TITLE"
	world.setup_players(core.players)

func _start_new_match() -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	core.start_game(cid)
	last_event_id = 0
	draft_price = 450
	draft_use_swap = false
	show_rules = false
	world.is_title_mode = false
	title_root.visible = false
	hud_root.visible = true
	self_portrait.texture = load(GameCore.CHARACTERS[cid]["portrait"]) as Texture2D
	world.setup_players(core.players)
	_sync_all()

func _sync_all() -> void:
	for ev in core.event_log:
		if int(ev["id"]) <= last_event_id:
			continue
		last_event_id = int(ev["id"])
		var t: String = ev["type"]
		if t == "SPEECH":
			var aid: String = ev["actor_id"]
			world.show_speech(aid, ev["text"])
			if aid != "landlord-owl":
				var pl := core.get_player(aid)
				if not pl.is_empty():
					sfx.play("chirp_" + pl["character_id"])
		else:
			subtitle_lbl.text = ev["text"]
			subtitle_timer = 3.6
			if t == "RENT_PAID" or t == "RENT_DEFAULTED":
				sfx.play("bell")

	world.sync_from_core(core, draft_use_swap)
	_refresh_hud()
	_refresh_overlay()
	_schedule_next_step()

func _refresh_hud() -> void:
	var human := core.get_player("p0")
	if human.is_empty():
		return

	top_night_lbl.text = "第 %d 夜  ·  %d/%d 轮" % [core.night, core.round_in_night, GameCore.ROUNDS_PER_NIGHT]
	var short: bool = human["alive"] and int(human["chips"]) < core.rent_amount
	top_rent_lbl.text = "本夜房租  $%d%s" % [core.rent_amount, "  （筹码不足）" if short else ""]
	top_rent_lbl.add_theme_color_override("font_color", Color(0.98, 0.42, 0.36) if short else Color(0.86, 0.78, 0.66))

	var dots := ""
	for i in range(int(human["total_chambers"])):
		dots += "○" if i < int(human["shots_fired"]) else "●"
	var tag := " · 掌柜" if core.merchant_id == "p0" else (" · 出局" if not human["alive"] else "")
	self_name_lbl.text = "%s%s" % [GameCore.CHARACTERS[human["character_id"]]["name"], tag]
	self_stats_lbl.text = "$%d   %s" % [int(human["chips"]), dots]

	for ch in action_row.get_children():
		ch.queue_free()
	action_dock.visible = false
	action_hint.text = ""

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		action_dock.visible = true
		var item: String = core.box["actual_item"]
		var is_bad := (item == "BOMB" or item == "SNIPE")
		action_header.text = "盒内秘窥：%s%s" % [
			GameCore.get_item_label(item, int(core.box["gold_value"])),
			"  ·  已武装掉包" if draft_use_swap else "",
		]
		action_header.add_theme_color_override("font_color", Color(1.0, 0.48, 0.42) if is_bad else Color(0.99, 0.86, 0.48))

		var b_minus := _make_painted_btn("−", Color(0.92, 0.88, 0.82), 24, 16.0, 68.0)
		b_minus.pressed.connect(func(): _adjust_price(-GameCore.PRICE_STEP))
		var b_deal := _make_painted_btn(
			("掉包开价 $%d" if draft_use_swap else "拍桌开价 $%d") % draft_price,
			Color(1.15, 0.72, 0.68) if draft_use_swap else Color(1.12, 1.02, 0.86),
			22,
			34.0,
			240.0
		)
		b_deal.pressed.connect(_confirm_merchant_price)
		var b_plus := _make_painted_btn("+", Color(0.92, 0.88, 0.82), 24, 16.0, 68.0)
		b_plus.pressed.connect(func(): _adjust_price(GameCore.PRICE_STEP))

		action_row.add_child(b_minus)
		action_row.add_child(b_deal)
		action_row.add_child(b_plus)
		action_hint.text = "也可直接点击桌上的黑匣子开价，或点击右侧老千牌"

	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		action_dock.visible = true
		var knows: bool = core.box["known_by"].has("p0")
		var truth := ("  ·  真相：%s" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
		action_header.text = "当前报价 $%d%s  （%.0f秒）" % [core.asking_price, truth, maxf(0.0, buyer_timer)]
		action_header.add_theme_color_override("font_color", Color(0.99, 0.86, 0.48))

		var b_buy := _make_painted_btn("买下开盒", Color(0.74, 1.15, 0.84), 22, 34.0)
		b_buy.disabled = not core.can_afford("p0")
		b_buy.pressed.connect(_do_human_buy)
		var b_pass := _make_painted_btn("跳过降价", Color(0.88, 0.82, 0.76), 22, 30.0)
		b_pass.pressed.connect(_do_human_pass)

		action_row.add_child(b_buy)
		action_row.add_child(b_pass)
		action_hint.text = "跳过后黑匣子降价 $50 滑给下家，可点击右侧手牌偷窥或掉包"

	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		action_dock.visible = true
		action_header.text = "借刀杀人 · 指定一名对手立刻开枪"
		action_header.add_theme_color_override("font_color", Color(1.0, 0.45, 0.40))
		for p in core.get_alive_players():
			if p["id"] == "p0":
				continue
			var b_t := _make_painted_btn(p["name"], Color(1.15, 0.68, 0.64), 20, 26.0)
			var tid: String = p["id"]
			b_t.pressed.connect(func(): _do_snipe(tid))
			action_row.add_child(b_t)
		action_hint.text = "也可以移动鼠标直接点击 3D 对手开火"

	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		action_dock.visible = true
		action_header.text = "命运轮盘 · 实弹概率 %s" % GameCore.get_odds_text(human)
		action_header.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36))
		var b_pull := _make_painted_btn("扣动扳机", Color(1.22, 0.62, 0.58), 24, 44.0)
		b_pull.pressed.connect(_do_human_pull)
		action_row.add_child(b_pull)
		action_hint.text = "或直接左键点击桌上的左轮手枪"

func _refresh_overlay() -> void:
	for ch in overlay_vbox.get_children():
		ch.queue_free()

	if show_rules:
		overlay_backdrop.visible = true
		overlay_vbox.add_child(_make_label("酒馆法则", 30, Color(0.99, 0.85, 0.48)))
		var body := _make_label("一、鼠标移动自由环顾牌桌，直接左键点击黑匣子、老千牌与左轮交互。\n二、掌柜偷看黑匣子后定一口价推给下家；买家选买下或跳过（降 $50）。\n三、若全员跳过：金币被酒馆没收，定时炸弹退回掌柜自吃一枪。\n四、每 3 轮猫头鹰房东收租（$600 → $900 → $1200），交不起余额清零并扣扳机；每夜补发 $200 续命底金。\n五、活到最后的唯一幸存者获胜。", 17)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(500, 0)
		overlay_vbox.add_child(body)
		var b := _make_painted_btn("明白", Color(1.05, 0.98, 0.85), 20, 42.0, 200.0)
		b.pressed.connect(func():
			show_rules = false
			_refresh_overlay()
		)
		overlay_vbox.add_child(b)
		return

	if core.phase == "RENT_COLLECTION":
		overlay_backdrop.visible = true
		overlay_vbox.add_child(_make_label("第 %d 夜 · 房东收租" % core.night, 28, Color(0.99, 0.85, 0.48)))
		overlay_vbox.add_child(_make_label("“房租 $%d——给钱，或者听响。”" % core.rent_amount, 17, Color(0.84, 0.76, 0.64)))
		for o in core.rent_outcomes:
			var pl := core.get_player(o["player_id"])
			var txt := "%s   ·   %s" % [pl["name"], ("结清 $%d" % int(o["amount"])) if o["paid"] else "交不起！余额清零并扣扳机"]
			overlay_vbox.add_child(_make_label(txt, 18, Color(1.0, 0.46, 0.40) if not o["paid"] else Color(0.92, 0.88, 0.78)))
		var next_txt := ("执行欠租惩罚" if not core.rent_queue.is_empty() else ("进入第 %d 夜" % (core.night + 1)))
		var b := _make_painted_btn(next_txt, Color(1.12, 1.0, 0.82), 22, 42.0)
		b.pressed.connect(func():
			core.act_advance_rent()
			if core.phase == "ROULETTE":
				sfx.play("spin")
				world.trigger_spin()
			_sync_all()
		)
		overlay_vbox.add_child(b)
		return

	if core.phase == "GAME_OVER":
		overlay_backdrop.visible = true
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and bool(w["is_human"])
		overlay_vbox.add_child(_make_label("唯一幸存者" if won else "牌局终结", 32, Color(0.99, 0.86, 0.46) if won else Color(1.0, 0.45, 0.40)))
		overlay_vbox.add_child(_make_label("今晚赢家：%s" % (w["name"] if not w.is_empty() else "无人生还"), 21))
		var h := core.get_player("p0")
		overlay_vbox.add_child(_make_label("坚持至第 %d 夜 · 买入 %d 次 · 坑人 %d 次 · 空枪逃生 %d 次" % [core.night, int(h["boxes_bought"]), int(h["swindles"]), int(h["bombs_survived"])], 15, Color(0.80, 0.72, 0.60)))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		var b1 := _make_painted_btn("再来一局", Color(1.12, 1.02, 0.84), 20, 32.0)
		b1.pressed.connect(_start_new_match)
		var b2 := _make_painted_btn("返回标题", Color(0.88, 0.82, 0.76), 20, 30.0)
		b2.pressed.connect(_enter_title_screen)
		row.add_child(b1)
		row.add_child(b2)
		overlay_vbox.add_child(row)
		return

	overlay_backdrop.visible = false

func _schedule_next_step() -> void:
	ai_cooldown = 0.0
	reveal_cooldown = 0.0
	buyer_timer = 0.0
	if core.phase == "BOX_REVEAL":
		reveal_cooldown = 2.8
		return
	if core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		buyer_timer = 15.0
		return
	var ai_act := core.decide_ai_action()
	if not ai_act.is_empty():
		ai_cooldown = 1.55 if ai_act["type"] == "PULL_TRIGGER" else 1.25

func _adjust_price(delta: int) -> void:
	draft_price = clampi(draft_price + delta, GameCore.MIN_ASKING_PRICE, GameCore.MAX_ASKING_PRICE)
	sfx.play("click")
	_refresh_hud()

func _confirm_merchant_price() -> void:
	if core.act_set_price("p0", draft_price, draft_use_swap):
		sfx.play("slam")
		sfx.play("slide")
		world.trigger_slam()
		draft_use_swap = false
		_sync_all()

func _do_human_buy() -> void:
	if core.act_buy_box("p0"):
		var it: String = core.last_resolution.get("item", "GOLD")
		sfx.play("gold" if (it == "GOLD" or it == "ROBIN_HOOD") else "bomb")
		_sync_all()

func _do_human_pass() -> void:
	if core.act_pass_box("p0"):
		sfx.play("slide")
		_sync_all()

func _do_snipe(tid: String) -> void:
	if core.act_choose_snipe("p0", tid):
		sfx.play("spin")
		world.trigger_spin()
		_sync_all()

func _do_human_pull() -> void:
	var res := core.act_pull_trigger("p0")
	if not res.is_empty():
		if res["live"]:
			sfx.play("bang")
			world.trigger_bang()
		else:
			sfx.play("click")
			world.trigger_click()
		_sync_all()

func _on_3d_interact(kind: String, meta: Dictionary) -> void:
	if kind == "BOX":
		if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
			_confirm_merchant_price()
		elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
			_do_human_buy()
	elif kind == "REVOLVER":
		if core.phase == "ROULETTE" and core.roulette_target_id == "p0":
			_do_human_pull()
	elif kind == "CARD":
		var ctype: String = str(meta.get("card_type", ""))
		if ctype == "PEEK":
			if core.act_use_peek("p0"):
				sfx.play("cheat")
				_sync_all()
		elif ctype == "SWAP":
			if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
				draft_use_swap = not draft_use_swap
				sfx.play("cheat")
				_sync_all()
			elif core.act_use_swap("p0"):
				sfx.play("cheat")
				_sync_all()
	elif kind == "OPPONENT":
		if core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
			_do_snipe(str(meta.get("player_id", "")))

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.keycode
	if world.is_title_mode:
		if k == KEY_A or k == KEY_LEFT:
			selected_char_idx = (selected_char_idx - 1 + 4) % 4
			_preview_selected_character()
		elif k == KEY_D or k == KEY_RIGHT:
			selected_char_idx = (selected_char_idx + 1) % 4
			_preview_selected_character()
		elif k == KEY_ENTER or k == KEY_SPACE:
			_start_new_match()
		return

	if k == KEY_M: sfx.muted = not sfx.muted
	elif k == KEY_TAB:
		show_rules = not show_rules
		_refresh_overlay()
	elif k == KEY_ESCAPE: _enter_title_screen()
	elif core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		if k == KEY_A or k == KEY_LEFT: _adjust_price(-GameCore.PRICE_STEP)
		elif k == KEY_D or k == KEY_RIGHT: _adjust_price(GameCore.PRICE_STEP)
		elif k == KEY_E or k == KEY_ENTER: _confirm_merchant_price()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		if k == KEY_E: _do_human_buy()
		elif k == KEY_Q: _do_human_pass()
	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		if k == KEY_SPACE or k == KEY_E: _do_human_pull()

func _process(dt: float) -> void:
	hover_lbl.text = world.hovered_prompt
	if subtitle_timer > 0.0:
		subtitle_timer -= dt
		if subtitle_timer <= 0.0:
			subtitle_lbl.text = ""
	if world.is_title_mode:
		return
	if reveal_cooldown > 0.0:
		reveal_cooldown -= dt
		if reveal_cooldown <= 0.0 and core.phase == "BOX_REVEAL":
			core.act_continue_reveal()
			if core.phase == "ROULETTE":
				sfx.play("spin")
				world.trigger_spin()
			_sync_all()
		return
	if buyer_timer > 0.0 and core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		buyer_timer -= dt
		if buyer_timer <= 0.0:
			_do_human_pass()
		else:
			var knows: bool = core.box["known_by"].has("p0")
			var truth := ("  ·  真相：%s" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
			action_header.text = "当前报价 $%d%s  （%.0f秒）" % [core.asking_price, truth, maxf(0.0, buyer_timer)]
		return
	if ai_cooldown > 0.0:
		ai_cooldown -= dt
		if ai_cooldown <= 0.0:
			_execute_ai_step()

func _execute_ai_step() -> void:
	var act := core.decide_ai_action()
	if act.is_empty():
		return
	match act["type"]:
		"SET_PRICE":
			core.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
			sfx.play("slam")
			sfx.play("slide")
			world.trigger_slam()
			world.set_mood(act["player_id"], "slam", 0.9)
		"USE_PEEK":
			core.act_use_peek(act["player_id"])
			sfx.play("cheat")
			world.set_mood(act["player_id"], "peek", 1.1)
		"USE_SWAP":
			core.act_use_swap(act["player_id"])
			sfx.play("cheat")
			world.set_mood(act["player_id"], "peek", 1.1)
		"BUY_BOX":
			core.act_buy_box(act["player_id"])
			var it: String = core.last_resolution.get("item", "GOLD")
			sfx.play("gold" if (it == "GOLD" or it == "ROBIN_HOOD") else "bomb")
		"PASS_BOX":
			core.act_pass_box(act["player_id"])
			sfx.play("slide")
		"CHOOSE_SNIPE":
			core.act_choose_snipe(act["player_id"], act["target_id"])
			sfx.play("spin")
			world.trigger_spin()
		"PULL_TRIGGER":
			var res := core.act_pull_trigger(act["player_id"])
			if not res.is_empty():
				if res["live"]:
					sfx.play("bang")
					world.trigger_bang()
				else:
					sfx.play("click")
					world.trigger_click()
	_sync_all()
