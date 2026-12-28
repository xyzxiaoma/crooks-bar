extends Node

## Main game controller for Crook's Bar (Godot 4).
## True diegetic Steam game UX:
## - ZERO 2D corner portrait boxes (opponent stats live on 3D brass table placards!)
## - ZERO webpage bars during AI turns (pure 3D tavern cinema!)
## - Direct mouse-look + 3D object click interaction + clean keyboard shortcuts!

var core := GameCore.new()
var world := TavernWorld.new()
var sfx := SfxSynth.new()

var selected_char_idx := 3  # Default: Deadpan Shiba
var draft_price := 450
var draft_use_swap := false
var last_event_id := 0
var ai_cooldown := 0.0
var reveal_cooldown := 0.0
var buyer_timer := 0.0
var show_rules := false
var subtitle_timer := 0.0

# Minimal CanvasLayer HUD (clean typography only, zero SaaS cards!)
var ui_layer := CanvasLayer.new()
var title_root := Control.new()
var hud_root := Control.new()
var top_left_lbl := Label.new()
var top_right_lbl := Label.new()
var bottom_left_lbl := Label.new()
var subtitle_lbl := Label.new()
var hover_lbl := Label.new()
var prompt_box := VBoxContainer.new()
var prompt_title := Label.new()
var prompt_actions := HBoxContainer.new()
var overlay_panel := PanelContainer.new()
var overlay_vbox := VBoxContainer.new()
var title_char_lbl := Label.new()

func _ready() -> void:
	add_child(world)
	add_child(sfx)
	add_child(ui_layer)
	world.interact_clicked.connect(_on_3d_interact)

	_build_title_ui()
	_build_hud_ui()
	_enter_title_screen()

func _make_label(text: String, size: int, col: Color = Color(0.95, 0.89, 0.77)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

func _make_game_btn(text: String, accent: Color = Color(0.84, 0.65, 0.28)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.62))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.03, 0.82)
	sb.border_color = accent
	sb.border_width_left = 3
	sb.border_width_bottom = 1
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(accent.r * 0.35, accent.g * 0.28, accent.b * 0.16, 0.92)
	sbh.border_width_left = 5
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	return b

func _build_title_ui() -> void:
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(title_root)

	var left := VBoxContainer.new()
	left.position = Vector2(56, 52)
	left.add_theme_constant_override("separation", 18)
	title_root.add_child(left)

	var logo_tex := load("res://assets/branding/logo-bilingual-sign.jpg") as Texture2D
	if logo_tex != null:
		var tr := TextureRect.new()
		tr.texture = logo_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(360, 202)
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = max(c.r, max(c.g, c.b));
	float mask = smoothstep(0.07, 0.17, lum);
	COLOR = vec4(c.rgb, mask);
}
"""
		var sm := ShaderMaterial.new()
		sm.shader = sh
		tr.material = sm
		left.add_child(tr)

	left.add_child(_make_label("四人桌面心理博弈 · 黑匣子推销 · 六发左轮", 14, Color(0.75, 0.66, 0.54)))

	var btn_play := _make_game_btn("推门入座   PLAY", Color(0.95, 0.76, 0.34))
	btn_play.add_theme_font_size_override("font_size", 24)
	btn_play.pressed.connect(_start_new_match)
	left.add_child(btn_play)

	var btn_swap_char := _make_game_btn("切换出战角色   [A / D]")
	btn_swap_char.pressed.connect(func(): _cycle_character(1))
	left.add_child(btn_swap_char)

	title_char_lbl = _make_label("", 16, Color(0.96, 0.80, 0.42))
	left.add_child(title_char_lbl)

	var btn_rules := _make_game_btn("酒馆法则   RULES")
	btn_rules.pressed.connect(func():
		show_rules = not show_rules
		_refresh_overlay()
	)
	left.add_child(btn_rules)

	var btn_quit := _make_game_btn("离开酒馆   QUIT", Color(0.65, 0.24, 0.22))
	btn_quit.pressed.connect(func(): get_tree().quit())
	left.add_child(btn_quit)

func _build_hud_ui() -> void:
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Ultra-minimal pure typography (NO card boxes, NO 2D opponent portraits!)
	top_left_lbl = _make_label("", 18, Color(0.96, 0.82, 0.48))
	top_left_lbl.position = Vector2(28, 22)
	hud_root.add_child(top_left_lbl)

	top_right_lbl = _make_label("[M] 音效   [TAB] 法则   [ESC] 标题", 14, Color(0.74, 0.66, 0.56))
	top_right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right_lbl.offset_left = -360
	top_right_lbl.offset_right = -28
	top_right_lbl.offset_top = 24
	top_right_lbl.offset_bottom = 48
	hud_root.add_child(top_right_lbl)

	bottom_left_lbl = _make_label("", 17, Color(0.94, 0.88, 0.76))
	bottom_left_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left_lbl.offset_left = 28
	bottom_left_lbl.offset_right = 340
	bottom_left_lbl.offset_top = -68
	bottom_left_lbl.offset_bottom = -18
	hud_root.add_child(bottom_left_lbl)

	# Subtle 3D Raycast Hover Prompt near bottom center
	hover_lbl = _make_label("", 16, Color(1.0, 0.88, 0.45))
	hover_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hover_lbl.offset_left = -280
	hover_lbl.offset_right = 280
	hover_lbl.offset_top = -175
	hover_lbl.offset_bottom = -145
	hud_root.add_child(hover_lbl)

	# Whisper-clean single subtitle line (auto-fades after 3.5s!)
	subtitle_lbl = _make_label("", 16, Color(0.94, 0.88, 0.76))
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_lbl.offset_left = -420
	subtitle_lbl.offset_right = 420
	subtitle_lbl.offset_top = -132
	subtitle_lbl.offset_bottom = -102
	hud_root.add_child(subtitle_lbl)

	# Minimal floating turn prompt (ONLY visible on human's turn — clean screen during AI turns!)
	prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_box.offset_left = -320
	prompt_box.offset_right = 320
	prompt_box.offset_top = -96
	prompt_box.offset_bottom = -18
	prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_box.add_theme_constant_override("separation", 8)
	prompt_title = _make_label("", 19, Color(0.98, 0.84, 0.46))
	prompt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_box.add_child(prompt_title)
	prompt_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_actions.add_theme_constant_override("separation", 10)
	prompt_box.add_child(prompt_actions)
	hud_root.add_child(prompt_box)

	# Centered theatrical overlay (ONLY for Rent Night, Game Over, or Rules)
	var ov_sb := StyleBoxFlat.new()
	ov_sb.bg_color = Color(0.06, 0.035, 0.025, 0.92)
	ov_sb.border_color = Color(0.84, 0.65, 0.28)
	ov_sb.set_border_width_all(2)
	ov_sb.set_content_margin_all(26)
	overlay_panel.add_theme_stylebox_override("panel", ov_sb)
	overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	overlay_panel.offset_left = -260
	overlay_panel.offset_right = 260
	overlay_panel.offset_top = -190
	overlay_panel.offset_bottom = 190
	overlay_panel.visible = false
	overlay_vbox.add_theme_constant_override("separation", 12)
	overlay_panel.add_child(overlay_vbox)
	ui_layer.add_child(overlay_panel)

func _enter_title_screen() -> void:
	world.is_title_mode = true
	title_root.visible = true
	hud_root.visible = false
	show_rules = false
	overlay_panel.visible = false
	_preview_selected_character()

func _cycle_character(delta: int) -> void:
	selected_char_idx = (selected_char_idx + delta + GameCore.CHARACTER_ORDER.size()) % GameCore.CHARACTER_ORDER.size()
	sfx.play("slide")
	_preview_selected_character()

func _preview_selected_character() -> void:
	var cid: String = GameCore.CHARACTER_ORDER[selected_char_idx]
	var prof: Dictionary = GameCore.CHARACTERS[cid]
	title_char_lbl.text = "当前出战：%s（%s）\n%s" % [prof["title"], prof["species"], prof["tagline"]]
	# Live-swap the 3D crooks seated around the tavern table behind the title menu!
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
	world.setup_players(core.players)
	_sync_all()

func _sync_all() -> void:
	# Process newly emitted game events for 3D speech, subtitles & SFX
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
			subtitle_timer = 3.8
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

	var rent_warn := " [筹码不足]" if (human["alive"] and int(human["chips"]) < core.rent_amount) else ""
	top_left_lbl.text = "第 %d 夜 · %d/%d 轮     房租 $%d%s" % [core.night, core.round_in_night, GameCore.ROUNDS_PER_NIGHT, core.rent_amount, rent_warn]
	top_left_lbl.add_theme_color_override("font_color", Color(0.98, 0.42, 0.36) if rent_warn != "" else Color(0.96, 0.82, 0.48))

	var dots := ""
	for i in range(int(human["total_chambers"])):
		dots += "○" if i < int(human["shots_fired"]) else "●"
	var state_tag := " [掌柜]" if core.merchant_id == "p0" else (" [已出局]" if not human["alive"] else "")
	bottom_left_lbl.text = "%s%s\n$%d   %s (%s)" % [
		human["name"], state_tag, int(human["chips"]), dots, GameCore.get_odds_text(human)
	]

	for ch in prompt_actions.get_children():
		ch.queue_free()
	prompt_box.visible = false

	# ONLY show clean floating prompts on human's turn — keep viewport spotless during AI turns!
	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == "p0":
		prompt_box.visible = true
		var item: String = core.box["actual_item"]
		prompt_title.text = "秘窥真相：%s   |   报价 $%d%s" % [
			GameCore.get_item_label(item, int(core.box["gold_value"])),
			draft_price,
			"   [已武装掉包]" if draft_use_swap else "",
		]
		var b_minus := _make_game_btn("−50 [A]")
		b_minus.pressed.connect(func(): _adjust_price(-GameCore.PRICE_STEP))
		var b_plus := _make_game_btn("+50 [D]")
		b_plus.pressed.connect(func(): _adjust_price(GameCore.PRICE_STEP))
		var b_deal := _make_game_btn("拍桌定价 $%d [E / 点击盒子]" % draft_price, Color(0.95, 0.76, 0.34))
		b_deal.pressed.connect(_confirm_merchant_price)
		prompt_actions.add_child(b_minus)
		prompt_actions.add_child(b_plus)
		prompt_actions.add_child(b_deal)

	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == "p0":
		prompt_box.visible = true
		var knows: bool = core.box["known_by"].has("p0")
		var truth := ("（偷窥真相：%s）" % GameCore.get_item_label(core.box["actual_item"], int(core.box["gold_value"]))) if knows else ""
		prompt_title.text = "掌柜报价 $%d %s   ·   %.0fs" % [core.asking_price, truth, maxf(0.0, buyer_timer)]
		var b_buy := _make_game_btn("买下开盒 -$%d [E / 点击盒子]" % core.asking_price, Color(0.28, 0.80, 0.48))
		b_buy.disabled = not core.can_afford("p0")
		b_buy.pressed.connect(_do_human_buy)
		var b_pass := _make_game_btn("跳过传给下家 -$50 [Q]")
		b_pass.pressed.connect(_do_human_pass)
		prompt_actions.add_child(b_buy)
		prompt_actions.add_child(b_pass)

	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p0":
		prompt_box.visible = true
		prompt_title.text = "借刀杀人！移动鼠标直接点击任意对手，或选择目标："
		for p in core.get_alive_players():
			if p["id"] == "p0":
				continue
			var b_t := _make_game_btn("%s ($%d · %s)" % [p["name"], int(p["chips"]), GameCore.get_odds_text(p)], Color(0.92, 0.28, 0.25))
			var tid: String = p["id"]
			b_t.pressed.connect(func(): _do_snipe(tid))
			prompt_actions.add_child(b_t)

	elif core.phase == "ROULETTE" and core.roulette_target_id == "p0":
		prompt_box.visible = true
		prompt_title.text = "命运轮盘 · 当前实弹率 %s" % GameCore.get_odds_text(human)
		var b_pull := _make_game_btn("扣动扳机 [空格 / 点击左轮]", Color(0.95, 0.25, 0.22))
		b_pull.pressed.connect(_do_human_pull)
		prompt_actions.add_child(b_pull)

func _refresh_overlay() -> void:
	for ch in overlay_vbox.get_children():
		ch.queue_free()

	if show_rules:
		overlay_panel.visible = true
		overlay_vbox.add_child(_make_label("酒馆法则 · HOUSE RULES", 22, Color(0.96, 0.80, 0.42)))
		overlay_vbox.add_child(_make_label("1. 鼠标移动自由环顾牌桌，直接点击 3D 盒子、桌上老千牌、左轮或对手交互。\n2. 掌柜偷看黑匣子后定价推给下家；买家选买下或跳过（降 $50）。\n3. 若全员跳过：金币没收，炸弹退回掌柜自吃一枪！\n4. 每 3 轮猫头鹰房东收租（$600 → $900 → $1200），交不起清零并扣扳机；每夜续命底金 +$200。\n5. 活到最后的唯一幸存者获胜。", 15))
		var b := _make_game_btn("明白")
		b.pressed.connect(func():
			show_rules = false
			_refresh_overlay()
		)
		overlay_vbox.add_child(b)
		return

	if core.phase == "RENT_COLLECTION":
		overlay_panel.visible = true
		overlay_vbox.add_child(_make_label("猫头鹰房东 · 第 %d 夜收租账单 ($%d)" % [core.night, core.rent_amount], 21, Color(0.96, 0.80, 0.42)))
		for o in core.rent_outcomes:
			var pl := core.get_player(o["player_id"])
			var txt := "%s —— %s" % [pl["name"], ("已结清 $%d" % int(o["amount"])) if o["paid"] else "交不起！余额清零并吃一发左轮"]
			overlay_vbox.add_child(_make_label(txt, 15, Color(0.96, 0.42, 0.36) if not o["paid"] else Color(0.88, 0.84, 0.74)))
		var next_txt := ("执行欠租惩罚（余 %d 人）" % core.rent_queue.size()) if not core.rent_queue.is_empty() else ("进入第 %d 夜（+$200 底金）" % (core.night + 1))
		var b := _make_game_btn(next_txt, Color(0.95, 0.76, 0.34))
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
		overlay_panel.visible = true
		var w := core.get_player(core.winner_id)
		var won: bool = (not w.is_empty()) and bool(w["is_human"])
		overlay_vbox.add_child(_make_label("唯一幸存者 · VICTORY" if won else "牌局终结 · TABLE CLOSED", 24, Color(0.96, 0.82, 0.42) if won else Color(0.96, 0.42, 0.36)))
		overlay_vbox.add_child(_make_label("今晚赢家：%s" % (w["name"] if not w.is_empty() else "无人生还"), 17))
		var h := core.get_player("p0")
		overlay_vbox.add_child(_make_label("你的战绩：坚持至第 %d 夜 · 买入 %d 次 · 坑人 %d 次 · 空枪逃生 %d 次" % [core.night, int(h["boxes_bought"]), int(h["swindles"]), int(h["bombs_survived"])], 14, Color(0.75, 0.66, 0.54)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var b1 := _make_game_btn("再来一局", Color(0.95, 0.76, 0.34))
		b1.pressed.connect(_start_new_match)
		var b2 := _make_game_btn("返回标题")
		b2.pressed.connect(_enter_title_screen)
		row.add_child(b1)
		row.add_child(b2)
		overlay_vbox.add_child(row)
		return

	overlay_panel.visible = false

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
		if k == KEY_A or k == KEY_LEFT: _cycle_character(-1)
		elif k == KEY_D or k == KEY_RIGHT: _cycle_character(1)
		elif k == KEY_ENTER or k == KEY_SPACE: _start_new_match()
		return

	if k == KEY_M:
		sfx.muted = not sfx.muted
	elif k == KEY_TAB:
		show_rules = not show_rules
		_refresh_overlay()
	elif k == KEY_ESCAPE:
		_enter_title_screen()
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
			prompt_title.text = "掌柜报价 $%d   ·   %.0fs" % [core.asking_price, maxf(0.0, buyer_timer)]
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
