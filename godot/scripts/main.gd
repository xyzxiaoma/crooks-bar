extends Node

## Main controller for Crook's Bar (Godot 4).
## Authentic Liar's Bar-inspired PC Game Experience:
## - Pure FPS mouse head-look (captured in-match; Esc releases cursor for Pause Menu)
## - 100% Keyboard-first controls with crisp bottom-right physical keycap prompts
## - Deliberate, suspenseful pacing: unlimited player thinking time + 3-stage Roulette suspense
## - High-contrast cinema typography (zero muddy dark text, zero clickable button clutter!)

var core := GameCore.new()
var world := TavernWorld.new()
var sfx := SfxSynth.new()
var game_font: Font

var selected_char_idx := 3  # Deadpan Shiba
var draft_price := 450
var draft_use_swap := false
var snipe_target_idx := 0
var last_event_id := 0

# Deliberate suspenseful pacing timers (NO rush timer on player turns!)
var ai_cooldown := 0.0
var reveal_cooldown := 0.0
var post_shot_hold := 0.0
var roulette_stage := 0  # 0=raise gun, 1=spin+silence, 2=pull trigger
var splash_timer := 0.0
var vignette_alpha := 0.0

var is_paused := false
var show_rules := false
var title_menu_idx := 0  # 0=Play, 1=Rules, 2=Quit

var ui_layer := CanvasLayer.new()
var tension_vignette := ColorRect.new()
var title_root := Control.new()
var hud_root := Control.new()

var title_char_name := Label.new()
var title_char_quote := Label.new()
var title_menu_btns: Array[Button] = []
var roster_buttons: Array[Button] = []

# High-contrast minimal corner HUD
var top_night_lbl := Label.new()
var top_rent_lbl := Label.new()
var top_hint_lbl := Label.new()
var self_chips_lbl := Label.new()
var self_chambers_lbl := Label.new()
var self_card_lbl := Label.new()

# Center-screen bold dramatic cinema splash (ONLY on major beats!)
var splash_lbl := Label.new()

# Center-bottom crisp decision focus readout (ONLY on your turn!)
var focus_dock := VBoxContainer.new()
var focus_sub_lbl := Label.new()
var focus_main_lbl := Label.new()

# Iconic Liar's Bar Bottom-Right Keycap Legend (ONLY shows currently valid keys!)
var keycap_dock := VBoxContainer.new()

# Lower-third Rent Night cinema ribbon (Landlord Owl stays 100% unobstructed!)
var rent_ribbon := PanelContainer.new()
var rent_vbox := VBoxContainer.new()

# Pause / Rules / Game Over sheet
var overlay_backdrop := ColorRect.new()
var overlay_panel := PanelContainer.new()
var overlay_vbox := VBoxContainer.new()

func _ready() -> void:
	game_font = UiAssets.get_game_font()
	add_child(world)
	add_child(sfx)
	add_child(ui_layer)

	_build_tension_vignette()
	_build_title_ui()
	_build_hud_ui()
	_enter_title_screen()

func _build_tension_vignette() -> void:
	tension_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	tension_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv * vec2(0.86, 1.0));
	float v = smoothstep(0.40, 1.25, d) * intensity;
	COLOR = vec4(0.32, 0.015, 0.015, v * 0.78);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	tension_vignette.material = sm
	ui_layer.add_child(tension_vignette)

func _make_label(text: String, size: int, col: Color = Color(0.97, 0.94, 0.86), outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", game_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.96))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.005, 0.94))
	return l

func _make_keycap_row(key_txt: String, action_txt: String, accent: Color = Color(0.96, 0.88, 0.68), highlight := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var act_lbl := _make_label(action_txt, 18, accent if highlight else Color(0.96, 0.93, 0.86), 4)
	act_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(act_lbl)

	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", UiAssets.make_keycap_style(accent, highlight))
	cap.custom_minimum_size = Vector2(46, 32)
	var kl := _make_label(key_txt, 15, Color(1.0, 0.96, 0.86), 2)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(kl)
	row.add_child(cap)
	return row

func _make_title_menu_btn(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", 32 if primary else 24)
	b.add_theme_color_override("font_color", Color(0.99, 0.86, 0.48) if primary else Color(0.90, 0.85, 0.76))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.72))
	b.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.005, 0.96))
	b.add_theme_constant_override("outline_size", 5)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.90, 0.70, 0.28, 0.15)
	hov.border_color = Color(0.99, 0.84, 0.42)
	hov.border_width_left = 3
	hov.content_margin_left = 14
	hov.content_margin_right = 24
	hov.content_margin_top = 4
	hov.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	return b

func _make_cinema_btn(text: String, accent: Color = Color(0.90, 0.74, 0.40), font_sz := 18, pad_h := 26.0, min_w := 180.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 44.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.97, 0.93, 0.84))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.88))
	b.add_theme_stylebox_override("normal", UiAssets.make_cinema_btn_style(accent, false, false, pad_h, 9.0))
	b.add_theme_stylebox_override("hover", UiAssets.make_cinema_btn_style(accent, true, false, pad_h, 9.0))
	b.add_theme_stylebox_override("pressed", UiAssets.make_cinema_btn_style(accent, true, false, pad_h, 9.0))
	return b

func _build_title_ui() -> void:
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(title_root)

	var veil := TextureRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.025, 0.015, 0.008, 0.90), Color(0.025, 0.015, 0.008, 0.48), Color(0.025, 0.015, 0.008, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.55])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	veil.texture = gtex
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_root.add_child(veil)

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
		tr.custom_minimum_size = Vector2(300, 200)
		left.add_child(tr)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	left.add_child(spacer)

	var btn_play := _make_title_menu_btn("◆  开始牌局", true)
	btn_play.pressed.connect(_start_new_match)
	var btn_rules := _make_title_menu_btn("    酒馆法则")
	btn_rules.pressed.connect(func():
		show_rules = not show_rules
		_refresh_overlay()
	)
	var btn_quit := _make_title_menu_btn("    离开酒馆")
	btn_quit.pressed.connect(func(): get_tree().quit())
	title_menu_btns = [btn_play, btn_rules, btn_quit]
	for b in title_menu_btns:
		left.add_child(b)

	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_box.offset_left = 54
	bottom_box.offset_right = 580
	bottom_box.offset_top = -188
	bottom_box.offset_bottom = -28
	bottom_box.add_theme_constant_override("separation", 8)
	title_root.add_child(bottom_box)

	title_char_name = _make_label("", 22, Color(0.99, 0.86, 0.50))
	title_char_quote = _make_label("", 15, Color(0.88, 0.83, 0.74))
	bottom_box.add_child(title_char_name)
	bottom_box.add_child(title_char_quote)

	var roster_row := HBoxContainer.new()
	roster_row.add_theme_constant_override("separation", 10)
	bottom_box.add_child(roster_row)

	roster_buttons.clear()
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(72, 88)
		var ptex := load(prof["portrait"]) as Texture2D
		if ptex != null:
			var img := TextureRect.new()
			img.texture = ptex
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			img.set_anchors_preset(Control.PRESET_FULL_RECT)
			img.offset_left = 2
			img.offset_right = -2
			img.offset_top = 2
			img.offset_bottom = -2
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

	# Bottom-right keyboard guide on title screen too
	var title_keys := VBoxContainer.new()
	title_keys.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	title_keys.offset_left = -300
	title_keys.offset_right = -34
	title_keys.offset_top = -120
	title_keys.offset_bottom = -28
	title_keys.alignment = BoxContainer.ALIGNMENT_END
	title_keys.add_theme_constant_override("separation", 8)
	title_keys.add_child(_make_keycap_row("A / D", "切换角色"))
	title_keys.add_child(_make_keycap_row("SPACE", "入座开局", Color(0.99, 0.84, 0.44), true))
	title_root.add_child(title_keys)

func _build_hud_ui() -> void:
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Top-Left: High-Contrast Crisp Night & Rent Stamp (100% legible over any dark wood!)
	var tl := VBoxContainer.new()
	tl.position = Vector2(30, 22)
	tl.add_theme_constant_override("separation", 3)
	top_night_lbl = _make_label("", 22, Color(0.99, 0.94, 0.80), 5)
	top_rent_lbl = _make_label("", 16, Color(0.92, 0.85, 0.72), 4)
	tl.add_child(top_night_lbl)
	tl.add_child(top_rent_lbl)
	hud_root.add_child(tl)

	# Top-Right: Ultra-clean minimal shortcut stamp (crisp white-ivory with heavy outline over brick!)
	top_hint_lbl = _make_label("TAB 战况    F1 法则    ESC 菜单", 15, Color(0.97, 0.93, 0.84, 0.92), 6)
	top_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_hint_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_hint_lbl.offset_left = -360
	top_hint_lbl.offset_right = -28
	top_hint_lbl.offset_top = 24
	top_hint_lbl.offset_bottom = 48
	hud_root.add_child(top_hint_lbl)

	# Bottom-Left: Pure Minimal Liar's Bar-Style Self Readout (NO clunky portrait card!)
	var bl := VBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 32
	bl.offset_right = 380
	bl.offset_top = -114
	bl.offset_bottom = -26
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 4)
	self_card_lbl = _make_label("", 15, Color(0.99, 0.84, 0.44), 4)
	self_chips_lbl = _make_label("", 28, Color(0.99, 0.95, 0.86), 5)
	self_chambers_lbl = _make_label("", 17, Color(0.92, 0.86, 0.76), 4)
	bl.add_child(self_card_lbl)
	bl.add_child(self_chips_lbl)
	bl.add_child(self_chambers_lbl)
	hud_root.add_child(bl)

	# Center-Screen Dramatic Cinema Splash (bold impactful callout ONLY on major reveals / shots!)
	splash_lbl = _make_label("", 38, Color(1.0, 0.92, 0.64), 7)
	splash_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_lbl.set_anchors_preset(Control.PRESET_CENTER)
	splash_lbl.offset_left = -460
	splash_lbl.offset_right = 460
	splash_lbl.offset_top = -170
	splash_lbl.offset_bottom = -100
	hud_root.add_child(splash_lbl)

	# Center-Bottom Focus Readout (ONLY visible when YOU have to make a decision!)
	focus_dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	focus_dock.offset_left = -360
	focus_dock.offset_right = 360
	focus_dock.offset_top = -132
	focus_dock.offset_bottom = -28
	focus_dock.alignment = BoxContainer.ALIGNMENT_END
	focus_dock.add_theme_constant_override("separation", 4)
	focus_sub_lbl = _make_label("", 18, Color(0.96, 0.90, 0.76), 5)
	focus_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	focus_main_lbl = _make_label("", 36, Color(1.0, 0.88, 0.46), 6)
	focus_main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	focus_dock.add_child(focus_sub_lbl)
	focus_dock.add_child(focus_main_lbl)
	hud_root.add_child(focus_dock)

	# Iconic Liar's Bar Bottom-Right Physical Keycap Stack (100% keyboard-driven!)
	keycap_dock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	keycap_dock.offset_left = -360
	keycap_dock.offset_right = -32
	keycap_dock.offset_top = -230
	keycap_dock.offset_bottom = -28
	keycap_dock.alignment = BoxContainer.ALIGNMENT_END
	keycap_dock.add_theme_constant_override("separation", 9)
	keycap_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(keycap_dock)

	# Lower-Third Rent Night Cinema Ribbon (Landlord Owl stays 100% unobstructed!)
	rent_ribbon.add_theme_stylebox_override("panel", UiAssets.make_cinema_ribbon_style())
	rent_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rent_ribbon.offset_left = 0
	rent_ribbon.offset_right = 0
	rent_ribbon.offset_top = -176
	rent_ribbon.offset_bottom = -24
	rent_ribbon.visible = false
	rent_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	rent_vbox.add_theme_constant_override("separation", 10)
	rent_ribbon.add_child(rent_vbox)
	ui_layer.add_child(rent_ribbon)

	# Calm Editorial Dark-Smoke Sheet (Pause / Rules / Game Over)
	overlay_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_backdrop.color = Color(0.015, 0.01, 0.006, 0.76)
	overlay_backdrop.visible = false
	ui_layer.add_child(overlay_backdrop)

	overlay_panel.add_theme_stylebox_override("panel", UiAssets.make_cinema_sheet_style())
	overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	overlay_panel.offset_left = -290
	overlay_panel.offset_right = 290
	overlay_panel.offset_top = -195
	overlay_panel.offset_bottom = 195
	overlay_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_vbox.add_theme_constant_override("separation", 14)
	overlay_panel.add_child(overlay_vbox)
	overlay_backdrop.add_child(overlay_panel)

func _update_mouse_capture() -> void:
	var need_cursor := world.is_title_mode or is_paused or show_rules or core.phase == "GAME_OVER"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if need_cursor else Input.MOUSE_MODE_CAPTURED

func _enter_title_screen() -> void:
	world.is_title_mode = true
	is_paused = false
	show_rules = false
	title_root.visible = true
	hud_root.visible = false
	rent_ribbon.visible = false
	overlay_backdrop.visible = false
	splash_lbl.text = ""
	splash_timer = 0.0
	_update_mouse_capture()
	_preview_selected_character()

func _preview_selected_character() -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var prof: Dictionary = GameCore.CHARACTERS[cid]
	title_char_name.text = "%s  ·  %s" % [prof["title"], prof["species"]]
	title_char_quote.text = prof["tagline"]

	for i in range(roster_buttons.size()):
		var sb := StyleBoxFlat.new()
		var sel := (i == selected_char_idx)
		sb.bg_color = Color(0.07, 0.045, 0.03)
		sb.border_color = Color(0.99, 0.84, 0.42) if sel else Color(0.45, 0.36, 0.22, 0.45)
		sb.set_border_width_all(2 if sel else 1)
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
	snipe_target_idx = 0
	is_paused = false
	show_rules = false
	post_shot_hold = 0.0
	roulette_stage = 0
	splash_lbl.text = ""
	splash_timer = 0.0
	world.is_title_mode = false
	title_root.visible = false
	hud_root.visible = true
	world.setup_players(core.players)
	_update_mouse_capture()
	_sync_all()

func _show_splash(text: String, col: Color = Color(1.0, 0.92, 0.64), dur := 2.4) -> void:
	splash_lbl.text = text
	splash_lbl.add_theme_color_override("font_color", col)
	splash_timer = dur

func _get_snipe_candidates() -> Array:
	var out: Array = []
	for p in core.get_alive_players():
		if p["id"] != "p0":
			out.append(p)
	return out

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
		elif t == "BOX_REVEALED":
			var it: String = core.last_resolution.get("item", "GOLD")
			var col := Color(1.0, 0.42, 0.36) if (it == "BOMB" or it == "SNIPE") else (Color(0.42, 0.96, 0.64) if it == "ROBIN_HOOD" else Color(1.0, 0.88, 0.46))
			_show_splash(ev["text"], col, 3.0)
		elif t == "ROULETTE_BANG":
			_show_splash(ev["text"], Color(1.0, 0.32, 0.28), 2.8)
		elif t == "ROULETTE_CLICK":
			_show_splash(ev["text"], Color(0.84, 0.96, 0.78), 2.2)
		elif t == "ROBIN_HOOD":
			_show_splash(ev["text"], Color(0.42, 0.96, 0.64), 3.0)
		elif t == "SNIPE_CHOSEN":
			_show_splash(ev["text"], Color(1.0, 0.44, 0.38), 2.4)
		elif t == "RENT_PAID" or t == "RENT_DEFAULTED":
			sfx.play("bell")

	if core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		var cands := _get_snipe_candidates()
		snipe_target_idx = clampi(snipe_target_idx, 0, maxi(0, cands.size() - 1))
		world.snipe_highlight_id = str(cands[snipe_target_idx]["id"]) if not cands.is_empty() else ""
	else:
		world.snipe_highlight_id = ""

	world.sync_from_core(core, draft_use_swap)
	_refresh_hud()
	_refresh_overlay()
	_update_mouse_capture()
	_schedule_next_step()

func _refresh_hud() -> void:
	var human := core.get_player("p0")
	if human.is_empty():
		return

	top_night_lbl.text = "第 %d 夜 · %d/%d 轮" % [core.night, core.round_in_night, GameCore.ROUNDS_PER_NIGHT]
	var short: bool = human["alive"] and int(human["chips"]) < core.rent_amount
	top_rent_lbl.text = "房租 $%d%s" % [core.rent_amount, "  （筹码不足）" if short else ""]
	top_rent_lbl.add_theme_color_override("font_color", Color(1.0, 0.46, 0.40) if short else Color(0.92, 0.85, 0.72))

	# Minimal bottom-left self status (no clunky portrait frame!)
	var role_tag := "  ·  掌柜" if core.merchant_id == "p0" else ("  ·  已出局" if not human["alive"] else "")
	self_chips_lbl.text = "$%d%s" % [int(human["chips"]), role_tag]
	var pips := ""
	for i in range(int(human["total_chambers"])):
		pips += "○ " if i < int(human["shots_fired"]) else "● "
	self_chambers_lbl.text = "%s  (%s)" % [pips.strip_edges(), GameCore.get_odds_text(human)]

	var cards: Array = human["cheat_cards"]
	if cards.is_empty() or not human["alive"]:
		self_card_lbl.text = ""
	else:
		var names: Array[String] = []
		for ctype in cards:
			names.append("偷窥镜" if ctype == "PEEK" else "掉包计")
		self_card_lbl.text = "手牌：%s" % " · ".join(names)

	# Rebuild contextual bottom-right keycaps & center focus readout
	for ch in keycap_dock.get_children():
		ch.queue_free()
	focus_dock.visible = false

	var already_peeked: bool = core.box.get("known_by", []).has("p0")
	var has_peek: bool = cards.has("PEEK") and not already_peeked
	var has_swap: bool = cards.has("SWAP")

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		focus_dock.visible = true
		var item: String = core.box["actual_item"]
		var is_bad := (item == "BOMB" or item == "SNIPE")
		focus_sub_lbl.text = "盒内秘窥 · %s%s" % [
			GameCore.get_item_label(item, int(core.box["gold_value"])),
			"  【已武装掉包】" if draft_use_swap else "",
		]
		focus_sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.46, 0.40) if is_bad else Color(0.99, 0.90, 0.62))
		focus_main_lbl.text = "◀   $%d   ▶" % draft_price
		focus_main_lbl.add_theme_color_override("font_color", Color(1.0, 0.50, 0.44) if draft_use_swap else Color(1.0, 0.88, 0.46))

		keycap_dock.add_child(_make_keycap_row("A / D", "调整报价"))
		if has_swap:
			keycap_dock.add_child(_make_keycap_row("F", "取消掉包" if draft_use_swap else "发动掉包计", Color(1.0, 0.46, 0.40), draft_use_swap))
		keycap_dock.add_child(_make_keycap_row("E", "拍桌开价", Color(0.99, 0.84, 0.44), true))

	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		focus_dock.visible = true
		var knows: bool = already_peeked
		var merch_name: String = core.get_player(core.merchant_id).get("name", "掌柜")
		var truth := ("  ·  真相：%s" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
		focus_sub_lbl.text = "%s 开价%s" % [merch_name, truth]
		focus_sub_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
		focus_main_lbl.text = "$%d" % core.asking_price
		focus_main_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.46) if core.can_afford("p0") else Color(0.75, 0.42, 0.38))

		if core.can_afford("p0"):
			keycap_dock.add_child(_make_keycap_row("E", "买下开盒", Color(0.45, 0.94, 0.64), true))
		keycap_dock.add_child(_make_keycap_row("Q", "跳过降价 (-$50)"))
		if has_peek:
			keycap_dock.add_child(_make_keycap_row("F", "发动偷窥镜", Color(0.99, 0.84, 0.44)))
		elif has_swap:
			keycap_dock.add_child(_make_keycap_row("F", "发动掉包计", Color(1.0, 0.46, 0.40)))

	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		focus_dock.visible = true
		var cands := _get_snipe_candidates()
		var tname := str(cands[snipe_target_idx]["name"]) if not cands.is_empty() else ""
		focus_sub_lbl.text = "借刀杀人 · 选择目标"
		focus_sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
		focus_main_lbl.text = "◀   %s   ▶" % tname
		focus_main_lbl.add_theme_color_override("font_color", Color(1.0, 0.38, 0.34))

		keycap_dock.add_child(_make_keycap_row("A / D", "切换目标"))
		keycap_dock.add_child(_make_keycap_row("E", "指定开枪", Color(1.0, 0.38, 0.34), true))

	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		focus_dock.visible = true
		focus_sub_lbl.text = "命运轮盘 · 实弹概率"
		focus_sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.55, 0.48))
		focus_main_lbl.text = GameCore.get_odds_text(human)
		focus_main_lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.30))

		keycap_dock.add_child(_make_keycap_row("SPACE", "扣动扳机", Color(1.0, 0.36, 0.32), true))

	elif core.phase == "RENT_COLLECTION":
		var next_txt := "接受审判" if not core.rent_queue.is_empty() else ("进入第 %d 夜" % (core.night + 1))
		keycap_dock.add_child(_make_keycap_row("SPACE", next_txt, Color(0.99, 0.84, 0.44), true))

func _refresh_overlay() -> void:
	for ch in overlay_vbox.get_children():
		ch.queue_free()
	for ch in rent_vbox.get_children():
		ch.queue_free()
	rent_ribbon.visible = false
	overlay_backdrop.visible = false

	if show_rules:
		overlay_backdrop.visible = true
		overlay_vbox.add_child(_make_label("酒馆法则", 28, Color(0.99, 0.86, 0.48)))
		var body := _make_label("一、鼠标自由转头观察对手微表情；全程键盘操作（右下角提示当前可用按键）。\n二、掌柜秘窥黑匣子后，[A/D] 调价、[E] 拍桌推给下家；买家 [E] 买下 或 [Q] 跳过（降 $50）。\n三、手握老千牌时按 [F] 发动偷窥镜或掉包计；按住 [TAB] 随时查看全场筹码与弹巢。\n四、全员跳过时：金币没收，炸弹退回掌柜自吃一枪。\n五、每 3 轮猫头鹰房东收租（$600 → $900 → $1200），欠租清零并扣扳机；每夜补发 $200 底金。", 16, Color(0.92, 0.88, 0.80), 3)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(500, 0)
		overlay_vbox.add_child(body)
		var b := _make_cinema_btn("明白  [F1 / ESC]", Color(0.94, 0.78, 0.40), 17, 30.0, 190.0)
		b.pressed.connect(func():
			show_rules = false
			_refresh_overlay()
			_update_mouse_capture()
		)
		overlay_vbox.add_child(b)
		return

	if is_paused and not world.is_title_mode:
		overlay_backdrop.visible = true
		overlay_vbox.add_child(_make_label("暂停", 28, Color(0.99, 0.86, 0.48)))
		var b_resume := _make_cinema_btn("继续牌局  [ESC]", Color(0.96, 0.80, 0.40), 18, 30.0, 220.0)
		b_resume.pressed.connect(func():
			is_paused = false
			_refresh_overlay()
			_update_mouse_capture()
		)
		var b_mute := _make_cinema_btn("音效：已关闭" if sfx.muted else "音效：已开启", Color(0.78, 0.74, 0.66), 17, 26.0, 220.0)
		b_mute.pressed.connect(func():
			sfx.muted = not sfx.muted
			_refresh_overlay()
		)
		var b_rules := _make_cinema_btn("酒馆法则", Color(0.78, 0.74, 0.66), 17, 26.0, 220.0)
		b_rules.pressed.connect(func():
			show_rules = true
			_refresh_overlay()
		)
		var b_menu := _make_cinema_btn("返回主菜单", Color(0.92, 0.42, 0.36), 17, 26.0, 220.0)
		b_menu.pressed.connect(_enter_title_screen)
		overlay_vbox.add_child(b_resume)
		overlay_vbox.add_child(b_mute)
		overlay_vbox.add_child(b_rules)
		overlay_vbox.add_child(b_menu)
		return

	if core.phase == "RENT_COLLECTION":
		rent_ribbon.visible = true
		var hdr := HBoxContainer.new()
		hdr.alignment = BoxContainer.ALIGNMENT_CENTER
		hdr.add_theme_constant_override("separation", 22)
		hdr.add_child(_make_label("第 %d 夜 · 房东收租 $%d" % [core.night, core.rent_amount], 24, Color(0.99, 0.86, 0.48), 5))
		hdr.add_child(_make_label("“给钱，或者听响。”", 17, Color(0.90, 0.85, 0.76), 4))
		rent_vbox.add_child(hdr)

		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 32)
		for o in core.rent_outcomes:
			var pl := core.get_player(o["player_id"])
			var paid := bool(o["paid"])
			var item_txt := "%s   %s" % [pl["name"], ("结清" if paid else "欠租 · 扣扳机")]
			var col := Color(0.95, 0.92, 0.84) if paid else Color(1.0, 0.44, 0.38)
			row.add_child(_make_label(item_txt, 18, col, 4))
		rent_vbox.add_child(row)
		return

	if core.phase == "GAME_OVER":
		overlay_backdrop.visible = true
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and bool(w["is_human"])
		overlay_vbox.add_child(_make_label("唯一幸存者" if won else "牌局终结", 30, Color(0.99, 0.86, 0.46) if won else Color(1.0, 0.42, 0.36)))
		overlay_vbox.add_child(_make_label("今晚赢家：%s" % (w["name"] if not w.is_empty() else "无人生还"), 21))
		var h := core.get_player("p0")
		overlay_vbox.add_child(_make_label("坚持 %d 夜 · 买入 %d · 坑人 %d · 空枪逃生 %d" % [core.night, int(h["boxes_bought"]), int(h["swindles"]), int(h["bombs_survived"])], 16, Color(0.86, 0.82, 0.74)))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		var b1 := _make_cinema_btn("再来一局  [SPACE]", Color(0.96, 0.80, 0.40), 18, 28.0, 190.0)
		b1.pressed.connect(_start_new_match)
		var b2 := _make_cinema_btn("返回标题", Color(0.75, 0.70, 0.62), 18, 26.0, 150.0)
		b2.pressed.connect(_enter_title_screen)
		row.add_child(b1)
		row.add_child(b2)
		overlay_vbox.add_child(row)

func _schedule_next_step() -> void:
	ai_cooldown = 0.0
	reveal_cooldown = 0.0
	roulette_stage = 0
	if post_shot_hold > 0.0:
		return
	if core.phase == "BOX_REVEAL":
		reveal_cooldown = 3.8
		return
	var ai_act := core.decide_ai_action()
	if not ai_act.is_empty():
		if ai_act["type"] == "PULL_TRIGGER":
			# 3-stage deliberate Roulette suspense! Stage 0: raise gun (1.5s) -> Stage 1: spin & silence (1.7s) -> Stage 2: pull!
			roulette_stage = 0
			ai_cooldown = 1.5
		else:
			# Generous thinking rhythm so player can comfortably read speech & observe faces!
			ai_cooldown = 2.6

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

func _do_human_cheat() -> void:
	var human := core.get_player("p0")
	if human.is_empty() or not human["alive"]:
		return
	var cards: Array = human["cheat_cards"]
	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		if cards.has("SWAP"):
			draft_use_swap = not draft_use_swap
			sfx.play("cheat")
			_sync_all()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		var already_peeked: bool = core.box.get("known_by", []).has("p0")
		if cards.has("PEEK") and not already_peeked:
			if core.act_use_peek("p0"):
				sfx.play("cheat")
				_sync_all()
		elif cards.has("SWAP"):
			if core.act_use_swap("p0"):
				sfx.play("cheat")
				_sync_all()

func _do_snipe_confirm() -> void:
	var cands := _get_snipe_candidates()
	if cands.is_empty():
		return
	var tid: String = str(cands[clampi(snipe_target_idx, 0, cands.size() - 1)]["id"])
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
		post_shot_hold = 2.4
		_sync_all()

func _do_advance_rent() -> void:
	core.act_advance_rent()
	if core.phase == "ROULETTE":
		sfx.play("spin")
		world.trigger_spin()
	_sync_all()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if not world.is_title_mode and not is_paused and not show_rules and core.phase != "GAME_OVER":
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.keycode

	if world.is_title_mode:
		if show_rules and (k == KEY_ESCAPE or k == KEY_F1 or k == KEY_SPACE):
			show_rules = false
			_refresh_overlay()
			return
		if k == KEY_A or k == KEY_LEFT:
			selected_char_idx = (selected_char_idx - 1 + 4) % 4
			sfx.play("slide")
			_preview_selected_character()
		elif k == KEY_D or k == KEY_RIGHT:
			selected_char_idx = (selected_char_idx + 1) % 4
			sfx.play("slide")
			_preview_selected_character()
		elif k == KEY_ENTER or k == KEY_SPACE:
			_start_new_match()
		elif k == KEY_F1:
			show_rules = not show_rules
			_refresh_overlay()
		return

	if k == KEY_F1:
		show_rules = not show_rules
		_refresh_overlay()
		_update_mouse_capture()
		return

	if k == KEY_ESCAPE:
		if show_rules:
			show_rules = false
		else:
			is_paused = not is_paused
		_refresh_overlay()
		_update_mouse_capture()
		return

	if is_paused or show_rules:
		return

	if k == KEY_M:
		sfx.muted = not sfx.muted
		return

	if core.phase == "GAME_OVER":
		if k == KEY_SPACE or k == KEY_ENTER:
			_start_new_match()
		return

	if post_shot_hold > 0.0:
		return

	if core.phase == "RENT_COLLECTION":
		if k == KEY_SPACE or k == KEY_E or k == KEY_ENTER:
			_do_advance_rent()
		return

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		if k == KEY_A or k == KEY_LEFT: _adjust_price(-GameCore.PRICE_STEP)
		elif k == KEY_D or k == KEY_RIGHT: _adjust_price(GameCore.PRICE_STEP)
		elif k == KEY_E or k == KEY_SPACE or k == KEY_ENTER: _confirm_merchant_price()
		elif k == KEY_F: _do_human_cheat()
	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		if k == KEY_E or k == KEY_ENTER: _do_human_buy()
		elif k == KEY_Q: _do_human_pass()
		elif k == KEY_F: _do_human_cheat()
	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		var cands := _get_snipe_candidates()
		if not cands.is_empty():
			if k == KEY_A or k == KEY_LEFT:
				snipe_target_idx = (snipe_target_idx - 1 + cands.size()) % cands.size()
				sfx.play("click")
				world.snipe_highlight_id = str(cands[snipe_target_idx]["id"])
				_refresh_hud()
			elif k == KEY_D or k == KEY_RIGHT:
				snipe_target_idx = (snipe_target_idx + 1) % cands.size()
				sfx.play("click")
				world.snipe_highlight_id = str(cands[snipe_target_idx]["id"])
				_refresh_hud()
			elif k == KEY_E or k == KEY_SPACE or k == KEY_ENTER:
				_do_snipe_confirm()
	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		if k == KEY_SPACE or k == KEY_E or k == KEY_ENTER:
			_do_human_pull()

func _process(dt: float) -> void:
	# Subtle heartbeat crimson vignette when YOU hold the revolver to your temple
	var in_self_roulette := (not world.is_title_mode) and core.phase == "ROULETTE" and core.roulette_target_id == "p0"
	var target_vig := (0.58 + sin(Time.get_ticks_msec() * 0.007) * 0.14) if in_self_roulette else 0.0
	vignette_alpha = lerpf(vignette_alpha, target_vig, 1.0 - exp(-dt * 4.0))
	var vm := tension_vignette.material as ShaderMaterial
	if vm != null:
		vm.set_shader_parameter("intensity", vignette_alpha)

	if splash_timer > 0.0:
		splash_timer -= dt
		if splash_timer <= 0.0:
			splash_lbl.text = ""

	if world.is_title_mode or is_paused or show_rules:
		return

	if post_shot_hold > 0.0:
		post_shot_hold -= dt
		if post_shot_hold <= 0.0:
			_schedule_next_step()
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

	if ai_cooldown > 0.0:
		ai_cooldown -= dt
		if ai_cooldown <= 0.0:
			_execute_ai_step()

func _execute_ai_step() -> void:
	var act := core.decide_ai_action()
	if act.is_empty():
		return

	# 3-stage Roulette suspense beat for AI opponents!
	if act["type"] == "PULL_TRIGGER":
		if roulette_stage == 0:
			roulette_stage = 1
			sfx.play("spin")
			world.trigger_spin()
			ai_cooldown = 1.7
			return
		var res := core.act_pull_trigger(act["player_id"])
		if not res.is_empty():
			if res["live"]:
				sfx.play("bang")
				world.trigger_bang()
			else:
				sfx.play("click")
				world.trigger_click()
		post_shot_hold = 2.4
		_sync_all()
		return

	match act["type"]:
		"SET_PRICE":
			core.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
			sfx.play("slam")
			sfx.play("slide")
			world.trigger_slam()
			world.set_mood(act["player_id"], "slam", 1.0)
		"USE_PEEK":
			core.act_use_peek(act["player_id"])
			sfx.play("cheat")
			world.set_mood(act["player_id"], "peek", 1.2)
		"USE_SWAP":
			core.act_use_swap(act["player_id"])
			sfx.play("cheat")
			world.set_mood(act["player_id"], "peek", 1.2)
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
	_sync_all()
