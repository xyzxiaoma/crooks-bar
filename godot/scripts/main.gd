extends Node

## Main controller for Crook's Bar (Godot 4).
## Minimalist Dark-Cinema Steam Game UI (Liar's Bar / Buckshot Roulette aesthetic):
## - Whisper-clean HUD: prompts ONLY appear when the player actually needs to act or on major events
## - Sleek smoked-glass & hairline antique-brass controls (ZERO clunky RPG frames or redundant hints!)
## - Lower-third cinema ribbon for Rent Night so Landlord Owl's 180-deg swivel stays 100% unobstructed
## - Subtle crimson heartbeat vignette during first-person Roulette gun-to-head suspense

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
var callout_timer := 0.0
var vignette_alpha := 0.0

var ui_layer := CanvasLayer.new()
var tension_vignette := ColorRect.new()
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
var callout_lbl := Label.new()
var hover_lbl := Label.new()

var action_dock := VBoxContainer.new()
var action_header := Label.new()
var action_row := HBoxContainer.new()

# Clean lower-third Rent Night cinema ribbon (NEVER blocks Landlord Owl!)
var rent_ribbon := PanelContainer.new()
var rent_vbox := VBoxContainer.new()

# Calm modal sheet ONLY for Rules & Game Over
var overlay_backdrop := ColorRect.new()
var overlay_panel := PanelContainer.new()
var overlay_vbox := VBoxContainer.new()

func _ready() -> void:
	game_font = UiAssets.get_game_font()
	add_child(world)
	add_child(sfx)
	add_child(ui_layer)
	world.interact_clicked.connect(_on_3d_interact)

	_build_tension_vignette()
	_build_title_ui()
	_build_hud_ui()
	_enter_title_screen()

func _build_tension_vignette() -> void:
	tension_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	tension_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tension_vignette.color = Color(0.45, 0.02, 0.02, 0.0)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv * vec2(0.85, 1.0));
	float v = smoothstep(0.42, 1.28, d) * intensity;
	COLOR = vec4(0.28, 0.015, 0.015, v * 0.72);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	tension_vignette.material = sm
	ui_layer.add_child(tension_vignette)

func _make_label(text: String, size: int, col: Color = Color(0.94, 0.89, 0.78)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", game_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.92))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.01, 0.82))
	return l

func _make_title_menu_btn(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", 32 if primary else 24)
	b.add_theme_color_override("font_color", Color(0.98, 0.84, 0.48) if primary else Color(0.86, 0.80, 0.70, 0.90))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.70))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.80, 0.34))
	b.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.92))
	b.add_theme_constant_override("outline_size", 4)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.86, 0.66, 0.25, 0.12)
	hov.border_color = Color(0.98, 0.82, 0.40)
	hov.border_width_left = 3
	hov.content_margin_left = 14
	hov.content_margin_right = 24
	hov.content_margin_top = 4
	hov.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	return b

## Sleek dark-cinema button (minimal smoked glass + hairline accent border)
func _make_cinema_btn(text: String, accent: Color = Color(0.88, 0.72, 0.38), font_sz := 19, pad_h := 26.0, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 44.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.86))
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.45, 0.40, 0.55))
	b.add_theme_stylebox_override("normal", UiAssets.make_cinema_btn_style(accent, false, false, pad_h, 9.0))
	b.add_theme_stylebox_override("hover", UiAssets.make_cinema_btn_style(accent, true, false, pad_h, 9.0))
	b.add_theme_stylebox_override("pressed", UiAssets.make_cinema_btn_style(accent, true, false, pad_h, 9.0))
	b.add_theme_stylebox_override("disabled", UiAssets.make_cinema_btn_style(accent, false, true, pad_h, 9.0))
	return b

func _make_subtle_link_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", game_font)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.80, 0.74, 0.64, 0.68))
	b.add_theme_color_override("font_hover_color", Color(0.99, 0.88, 0.54, 0.98))
	b.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.90))
	b.add_theme_constant_override("outline_size", 2)
	return b

func _build_title_ui() -> void:
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(title_root)

	var veil := TextureRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.03, 0.018, 0.01, 0.88), Color(0.03, 0.018, 0.01, 0.45), Color(0.03, 0.018, 0.01, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.54])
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

	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_box.offset_left = 54
	bottom_box.offset_right = 560
	bottom_box.offset_top = -182
	bottom_box.offset_bottom = -28
	bottom_box.add_theme_constant_override("separation", 8)
	title_root.add_child(bottom_box)

	title_char_name = _make_label("", 21, Color(0.98, 0.85, 0.48))
	title_char_quote = _make_label("", 14, Color(0.82, 0.76, 0.66, 0.85))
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

func _build_hud_ui() -> void:
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Top-Left: Whisper-quiet Night & Rent indicator
	var tl := VBoxContainer.new()
	tl.position = Vector2(28, 20)
	tl.add_theme_constant_override("separation", 2)
	top_night_lbl = _make_label("", 19, Color(0.95, 0.86, 0.64, 0.88))
	top_rent_lbl = _make_label("", 14, Color(0.80, 0.74, 0.64, 0.72))
	tl.add_child(top_night_lbl)
	tl.add_child(top_rent_lbl)
	hud_root.add_child(tl)

	# Top-Right: Low-profile utility links
	var tr_bar := HBoxContainer.new()
	tr_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_bar.offset_left = -220
	tr_bar.offset_right = -24
	tr_bar.offset_top = 18
	tr_bar.offset_bottom = 44
	tr_bar.alignment = BoxContainer.ALIGNMENT_END
	tr_bar.add_theme_constant_override("separation", 12)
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

	# Bottom-Left: Compact self medallion + chips & chamber status
	var bl := HBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 26
	bl.offset_right = 310
	bl.offset_top = -78
	bl.offset_bottom = -20
	bl.add_theme_constant_override("separation", 10)
	hud_root.add_child(bl)

	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.06, 0.04, 0.03)
	fsb.border_color = Color(0.84, 0.66, 0.32, 0.65)
	fsb.set_border_width_all(1)
	fsb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", fsb)
	frame.custom_minimum_size = Vector2(48, 56)
	self_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	self_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(self_portrait)
	bl.add_child(frame)

	var bl_txt := VBoxContainer.new()
	bl_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	bl_txt.add_theme_constant_override("separation", 2)
	self_name_lbl = _make_label("", 17, Color(0.96, 0.87, 0.62, 0.92))
	self_stats_lbl = _make_label("", 16, Color(0.92, 0.87, 0.78, 0.88))
	bl_txt.add_child(self_name_lbl)
	bl_txt.add_child(self_stats_lbl)
	bl.add_child(bl_txt)

	# Minimal 3D Hover Prompt (ONLY shown when hovering a directly-clickable 3D object & not redundant!)
	hover_lbl = _make_label("", 16, Color(1.0, 0.90, 0.58, 0.94))
	hover_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hover_lbl.offset_left = -220
	hover_lbl.offset_right = 220
	hover_lbl.offset_top = -148
	hover_lbl.offset_bottom = -122
	hud_root.add_child(hover_lbl)

	# Dramatic Event Callout (ONLY flashes briefly on big moments: reveal / click / bang / rent!)
	callout_lbl = _make_label("", 22, Color(0.98, 0.91, 0.76))
	callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callout_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	callout_lbl.offset_left = -380
	callout_lbl.offset_right = 380
	callout_lbl.offset_top = -182
	callout_lbl.offset_bottom = -148
	hud_root.add_child(callout_lbl)

	# Bottom-Center Action Dock (Minimal — ONLY visible on your turn, ZERO redundant hint lines!)
	action_dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	action_dock.offset_left = -320
	action_dock.offset_right = 320
	action_dock.offset_top = -104
	action_dock.offset_bottom = -20
	action_dock.alignment = BoxContainer.ALIGNMENT_CENTER
	action_dock.add_theme_constant_override("separation", 8)

	action_header = _make_label("", 18, Color(0.98, 0.86, 0.52))
	action_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_dock.add_child(action_header)

	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 10)
	action_dock.add_child(action_row)
	hud_root.add_child(action_dock)

	# Lower-Third Rent Night Cinema Ribbon (Landlord Owl stays 100% visible in center screen!)
	rent_ribbon.add_theme_stylebox_override("panel", UiAssets.make_cinema_ribbon_style())
	rent_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rent_ribbon.offset_left = 0
	rent_ribbon.offset_right = 0
	rent_ribbon.offset_top = -186
	rent_ribbon.offset_bottom = -26
	rent_ribbon.visible = false
	rent_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	rent_vbox.add_theme_constant_override("separation", 10)
	rent_ribbon.add_child(rent_vbox)
	ui_layer.add_child(rent_ribbon)

	# Calm Editorial Dark-Smoke Sheet ONLY for Rules & Game Over
	overlay_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_backdrop.color = Color(0.02, 0.012, 0.008, 0.72)
	overlay_backdrop.visible = false
	ui_layer.add_child(overlay_backdrop)

	overlay_panel.add_theme_stylebox_override("panel", UiAssets.make_cinema_sheet_style())
	overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	overlay_panel.offset_left = -290
	overlay_panel.offset_right = 290
	overlay_panel.offset_top = -190
	overlay_panel.offset_bottom = 190
	overlay_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_vbox.add_theme_constant_override("separation", 14)
	overlay_panel.add_child(overlay_vbox)
	overlay_backdrop.add_child(overlay_panel)

func _enter_title_screen() -> void:
	world.is_title_mode = true
	title_root.visible = true
	hud_root.visible = false
	show_rules = false
	rent_ribbon.visible = false
	overlay_backdrop.visible = false
	callout_lbl.text = ""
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
		sb.border_color = Color(0.98, 0.82, 0.40) if sel else Color(0.45, 0.36, 0.22, 0.45)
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
	show_rules = false
	callout_lbl.text = ""
	callout_timer = 0.0
	world.is_title_mode = false
	title_root.visible = false
	hud_root.visible = true
	self_portrait.texture = load(GameCore.CHARACTERS[cid]["portrait"]) as Texture2D
	world.setup_players(core.players)
	_sync_all()

func _show_callout(text: String, col: Color = Color(0.98, 0.91, 0.76), dur := 2.2) -> void:
	callout_lbl.text = text
	callout_lbl.add_theme_color_override("font_color", col)
	callout_timer = dur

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
			_show_callout(ev["text"], Color(1.0, 0.88, 0.52), 2.4)
		elif t == "ROULETTE_BANG":
			_show_callout(ev["text"], Color(1.0, 0.36, 0.32), 2.6)
		elif t == "ROULETTE_CLICK":
			_show_callout(ev["text"], Color(0.86, 0.94, 0.80), 2.0)
		elif t == "ROBIN_HOOD":
			_show_callout(ev["text"], Color(0.45, 0.95, 0.65), 2.6)
		elif t == "SNIPE_CHOSEN":
			_show_callout(ev["text"], Color(1.0, 0.45, 0.40), 2.2)
		elif t == "RENT_PAID" or t == "RENT_DEFAULTED":
			sfx.play("bell")

	world.sync_from_core(core, draft_use_swap)
	_refresh_hud()
	_refresh_overlay()
	_schedule_next_step()

func _refresh_hud() -> void:
	var human := core.get_player("p0")
	if human.is_empty():
		return

	top_night_lbl.text = "第 %d 夜 · %d/%d" % [core.night, core.round_in_night, GameCore.ROUNDS_PER_NIGHT]
	var short: bool = human["alive"] and int(human["chips"]) < core.rent_amount
	top_rent_lbl.text = "房租 $%d%s" % [core.rent_amount, " · 不足" if short else ""]
	top_rent_lbl.add_theme_color_override("font_color", Color(0.98, 0.44, 0.38, 0.92) if short else Color(0.80, 0.74, 0.64, 0.72))

	var odds := GameCore.get_odds_text(human)
	var tag := " · 掌柜" if core.merchant_id == "p0" else (" · 出局" if not human["alive"] else "")
	self_name_lbl.text = "%s%s" % [GameCore.CHARACTERS[human["character_id"]]["name"], tag]
	self_stats_lbl.text = "$%d   %s" % [int(human["chips"]), odds]

	for ch in action_row.get_children():
		ch.queue_free()
	action_dock.visible = false

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		action_dock.visible = true
		var item: String = core.box["actual_item"]
		var is_bad := (item == "BOMB" or item == "SNIPE")
		action_header.text = "%s%s" % [
			GameCore.get_item_label(item, int(core.box["gold_value"])),
			"  ·  已掉包" if draft_use_swap else "",
		]
		action_header.add_theme_color_override("font_color", Color(1.0, 0.48, 0.42) if is_bad else Color(0.98, 0.86, 0.50))

		var b_minus := _make_cinema_btn("−", Color(0.82, 0.74, 0.60), 20, 14.0, 48.0)
		b_minus.pressed.connect(func(): _adjust_price(-GameCore.PRICE_STEP))
		var b_deal := _make_cinema_btn(
			("掉包开价 $%d" if draft_use_swap else "开价 $%d") % draft_price,
			Color(0.96, 0.38, 0.34) if draft_use_swap else Color(0.94, 0.76, 0.36),
			19,
			28.0,
			190.0
		)
		b_deal.pressed.connect(_confirm_merchant_price)
		var b_plus := _make_cinema_btn("+", Color(0.82, 0.74, 0.60), 20, 14.0, 48.0)
		b_plus.pressed.connect(func(): _adjust_price(GameCore.PRICE_STEP))

		action_row.add_child(b_minus)
		action_row.add_child(b_deal)
		action_row.add_child(b_plus)

	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		action_dock.visible = true
		var knows: bool = core.box["known_by"].has("p0")
		var truth := ("  ·  %s" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
		action_header.text = "报价 $%d%s   %.0fs" % [core.asking_price, truth, maxf(0.0, buyer_timer)]
		action_header.add_theme_color_override("font_color", Color(0.98, 0.86, 0.50))

		var b_buy := _make_cinema_btn("买下开盒", Color(0.42, 0.86, 0.58), 19, 28.0)
		b_buy.disabled = not core.can_afford("p0")
		b_buy.pressed.connect(_do_human_buy)
		var b_pass := _make_cinema_btn("跳过", Color(0.78, 0.72, 0.62), 19, 24.0)
		b_pass.pressed.connect(_do_human_pass)

		action_row.add_child(b_buy)
		action_row.add_child(b_pass)

	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		action_dock.visible = true
		action_header.text = "借刀杀人 · 选择目标"
		action_header.add_theme_color_override("font_color", Color(1.0, 0.44, 0.38))
		for p in core.get_alive_players():
			if p["id"] == "p0":
				continue
			var b_t := _make_cinema_btn(p["name"], Color(0.96, 0.38, 0.34), 18, 22.0)
			var tid: String = p["id"]
			b_t.pressed.connect(func(): _do_snipe(tid))
			action_row.add_child(b_t)

	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		action_dock.visible = true
		action_header.text = "实弹概率 %s" % odds
		action_header.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36))
		var b_pull := _make_cinema_btn("扣动扳机", Color(0.96, 0.32, 0.28), 21, 36.0)
		b_pull.pressed.connect(_do_human_pull)
		action_row.add_child(b_pull)

func _refresh_overlay() -> void:
	for ch in overlay_vbox.get_children():
		ch.queue_free()
	for ch in rent_vbox.get_children():
		ch.queue_free()
	rent_ribbon.visible = false
	overlay_backdrop.visible = false

	if show_rules:
		overlay_backdrop.visible = true
		overlay_vbox.add_child(_make_label("酒馆法则", 26, Color(0.98, 0.85, 0.48)))
		var body := _make_label("一、鼠标移动自由环顾牌桌，直接点击黑匣子、老千牌与左轮交互。\n二、掌柜秘窥黑匣子后定价推给下家；买家选买下或跳过（降 $50）。\n三、全员跳过时：金币没收，炸弹退回掌柜自吃一枪。\n四、每 3 轮猫头鹰房东收租（$600 → $900 → $1200），欠租余额清零并扣扳机；每夜补发 $200 底金。\n五、唯一幸存者获胜。", 16, Color(0.88, 0.83, 0.74))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(490, 0)
		overlay_vbox.add_child(body)
		var b := _make_cinema_btn("明白", Color(0.92, 0.76, 0.38), 18, 36.0, 150.0)
		b.pressed.connect(func():
			show_rules = false
			_refresh_overlay()
		)
		overlay_vbox.add_child(b)
		return

	# Rent Night: Sleek Lower-Third Cinema Ribbon leaving Landlord Owl 100% unobstructed!
	if core.phase == "RENT_COLLECTION":
		rent_ribbon.visible = true
		var hdr := HBoxContainer.new()
		hdr.alignment = BoxContainer.ALIGNMENT_CENTER
		hdr.add_theme_constant_override("separation", 20)
		hdr.add_child(_make_label("第 %d 夜 · 收租 $%d" % [core.night, core.rent_amount], 22, Color(0.98, 0.85, 0.48)))
		hdr.add_child(_make_label("“给钱，或者听响。”", 16, Color(0.80, 0.74, 0.64, 0.85)))
		rent_vbox.add_child(hdr)

		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 28)
		for o in core.rent_outcomes:
			var pl := core.get_player(o["player_id"])
			var paid := bool(o["paid"])
			var item_txt := "%s  %s" % [pl["name"], ("结清" if paid else "欠租 · 扣扳机")]
			var col := Color(0.95, 0.91, 0.82) if paid else Color(1.0, 0.46, 0.40)
			row.add_child(_make_label(item_txt, 17, col))
		rent_vbox.add_child(row)

		var next_txt := ("接受审判" if not core.rent_queue.is_empty() else ("进入第 %d 夜" % (core.night + 1)))
		var accent := Color(0.96, 0.36, 0.32) if not core.rent_queue.is_empty() else Color(0.94, 0.76, 0.36)
		var b := _make_cinema_btn(next_txt, accent, 18, 34.0)
		b.pressed.connect(func():
			core.act_advance_rent()
			if core.phase == "ROULETTE":
				sfx.play("spin")
				world.trigger_spin()
			_sync_all()
		)
		rent_vbox.add_child(b)
		return

	if core.phase == "GAME_OVER":
		overlay_backdrop.visible = true
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and bool(w["is_human"])
		overlay_vbox.add_child(_make_label("唯一幸存者" if won else "牌局终结", 28, Color(0.99, 0.86, 0.46) if won else Color(1.0, 0.44, 0.38)))
		overlay_vbox.add_child(_make_label("今晚赢家：%s" % (w["name"] if not w.is_empty() else "无人生还"), 20))
		var h := core.get_player("p0")
		overlay_vbox.add_child(_make_label("第 %d 夜 · 买入 %d · 坑人 %d · 空枪逃生 %d" % [core.night, int(h["boxes_bought"]), int(h["swindles"]), int(h["bombs_survived"])], 15, Color(0.78, 0.72, 0.62)))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		var b1 := _make_cinema_btn("再来一局", Color(0.94, 0.76, 0.36), 18, 28.0)
		b1.pressed.connect(_start_new_match)
		var b2 := _make_cinema_btn("返回标题", Color(0.75, 0.70, 0.62), 18, 26.0)
		b2.pressed.connect(_enter_title_screen)
		row.add_child(b1)
		row.add_child(b2)
		overlay_vbox.add_child(row)

func _schedule_next_step() -> void:
	ai_cooldown = 0.0
	reveal_cooldown = 0.0
	buyer_timer = 0.0
	if core.phase == "BOX_REVEAL":
		reveal_cooldown = 2.6
		return
	if core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		buyer_timer = 15.0
		return
	var ai_act := core.decide_ai_action()
	if not ai_act.is_empty():
		ai_cooldown = 1.85 if ai_act["type"] == "PULL_TRIGGER" else 1.20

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
	# Only show hover prompt for direct 3D props when it doesn't duplicate the bottom dock!
	var hp := world.hovered_prompt
	if hp == "扣动扳机" and core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		hp = ""
	hover_lbl.text = hp

	# Subtle heartbeat crimson vignette when YOU are holding the revolver to your temple
	var in_self_roulette := (not world.is_title_mode) and core.phase == "ROULETTE" and core.roulette_target_id == "p0"
	var target_vig := (0.62 + sin(Time.get_ticks_msec() * 0.009) * 0.16) if in_self_roulette else 0.0
	vignette_alpha = lerpf(vignette_alpha, target_vig, 1.0 - exp(-dt * 5.0))
	var vm := tension_vignette.material as ShaderMaterial
	if vm != null:
		vm.set_shader_parameter("intensity", vignette_alpha)

	if callout_timer > 0.0:
		callout_timer -= dt
		if callout_timer <= 0.0:
			callout_lbl.text = ""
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
			var truth := ("  ·  %s" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
			action_header.text = "报价 $%d%s   %.0fs" % [core.asking_price, truth, maxf(0.0, buyer_timer)]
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
