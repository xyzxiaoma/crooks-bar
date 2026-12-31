class_name MatchHud
extends Control

signal action_requested(action_id: String)

## Luxury 1920s Art-Deco Speakeasy Borderless HUD for Crook's Bar.
## - ZERO boxy dashboard frames or wireframe rectangles around HUD corners
## - Top-Left: Art-Deco Roman Night badge + crisp phase pill + brass diamond underline + pulsing Rent shortfall indicator
## - Top-Center: Highlighted Opponent Status Strip + Unmistakable Active Turn Objective Banner
## - Top-Right: Quiet floating utility keycaps (TAB / F1 / ESC) + Mic status pill
## - Upper-Center (TAB): Borderless translucent dark-mahogany & gold-hairline 4-player live table ledger
## - Bottom-Left: Fanned tarot hand with crisp 1-line badge + machined RevolverCylinderControl + live odds pill
##   + luminous Cinzel chips + dedicated right-side floating chip delta lane (zero overlap with cards!)
## - Center-Bottom: Feathered translucent dark-velvet radial scrim + High-Contrast Box-Interior Tactical Strip
##   + Art-Deco diamond-flanked brass dial with color-tiered price glow
## - Bottom-Right: Prominent Primary Turn Action Pills + Clear Brass Divider + Quieter [1]-[5] Social Emotes

const SOCIAL_CD_BAR_W := 248.0

## Crisp custom-drawn brass/crimson turn arrow indicator (zero Unicode/emoji hacks!)
class _ActiveTurnMarker extends Control:
	var accent_color := CrooksTheme.BRASS_HOT:
		set(v):
			accent_color = v
			queue_redraw()

	func _init(p_col: Color = CrooksTheme.BRASS_HOT, p_size := Vector2(9, 10)) -> void:
		accent_color = p_col
		custom_minimum_size = p_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var hw := size.x * 0.40
		var hh := size.y * 0.42
		var pts := PackedVector2Array([
			c + Vector2(-hw, -hh),
			c + Vector2(hw, 0.0),
			c + Vector2(-hw, hh),
		])
		var sh := PackedVector2Array([
			pts[0] + Vector2(0.8, 1.2),
			pts[1] + Vector2(0.8, 1.2),
			pts[2] + Vector2(0.8, 1.2),
		])
		draw_colored_polygon(sh, Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.85))
		draw_colored_polygon(pts, accent_color)

## Compact 3-bar animated voice soundwave glyph next to speaking opponents (zero emojis!)
class _VoiceWaveGlyph extends Control:
	var level := 0.0:
		set(v):
			level = clampf(v, 0.0, 1.0)
			queue_redraw()
	var phase := 0.0:
		set(v):
			phase = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(14, 14)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if level <= 0.03:
			return
		var col := CrooksTheme.FELT_SAFE.lerp(CrooksTheme.BRASS_HOT, clampf(level * 0.85, 0.0, 1.0))
		var weights := [0.62, 1.0, 0.74]
		var bar_w := 2.6
		var gap := 2.0
		var start_x := (size.x - (bar_w * 3.0 + gap * 2.0)) * 0.5
		for i in range(3):
			var wobble := 0.72 + 0.28 * sin(phase + float(i) * 1.9)
			var h := maxf(3.0, size.y * clampf(level * weights[i] * wobble, 0.18, 1.0))
			var x := start_x + float(i) * (bar_w + gap)
			var y := (size.y - h) * 0.5
			draw_rect(Rect2(Vector2(x, y), Vector2(bar_w, h)), col, true)

## Compact vintage etched mic icon + mini 4-bar level indicator for Top-Right HUD badge
class _HudMicGlyph extends Control:
	var speaking := false:
		set(v):
			speaking = v
			queue_redraw()
	var muted := false:
		set(v):
			muted = v
			queue_redraw()
	var level := 0.0:
		set(v):
			level = clampf(v, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.BLOOD_DANGER if muted else (CrooksTheme.FELT_SAFE if speaking else CrooksTheme.BRASS_GOLD)
		if speaking and not muted:
			draw_circle(c, 7.5, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.18 + level * 0.22))
		var cap := Rect2(Vector2(c.x - 2.6, c.y - 6.0), Vector2(5.2, 7.2))
		draw_rect(cap, Color(col.r, col.g, col.b, 0.30), true)
		draw_rect(cap, col, false, 1.3)
		draw_arc(Vector2(c.x, c.y - 0.5), 4.8, 0.15, PI - 0.15, 14, col, 1.2, true)
		draw_line(Vector2(c.x, c.y + 4.3), Vector2(c.x, c.y + 6.4), col, 1.3, true)
		draw_line(Vector2(c.x - 3.0, c.y + 6.4), Vector2(c.x + 3.0, c.y + 6.4), col, 1.3, true)
		if muted:
			draw_line(Vector2(c.x - 6.2, c.y - 6.0), Vector2(c.x + 6.2, c.y + 6.0), CrooksTheme.BLOOD_DANGER, 1.6, true)

var _local_pid := "p0"

var _night_lbl: Label
var _phase_pill: PanelContainer
var _phase_tag_lbl: Label
var _timer_pill: PanelContainer
var _timer_lbl: Label
var _timer_pulse_tw: Tween = null
var _last_timer_sec := -1
var _rent_amount_lbl: Label
var _rent_warn_pill: PanelContainer
var _rent_warn_lbl: Label
var _rent_pulse_tw: Tween = null

var _util_row: HBoxContainer
var _util_caps: Dictionary = {}

# Top-Right Sleek Mic Status Pill (below TAB/F1/ESC — zero overlap with bottom docks or opp strip!)
var _mic_badge: PanelContainer
var _mic_glyph: _HudMicGlyph
var _mic_status_lbl: Label
var _mic_wave: _VoiceWaveGlyph
var _mic_mode := "vad"
var _mic_muted := false
var _mic_speaking := false
var _mic_rms := 0.0
var _voice_anim_t := 0.0

# Always-visible lightweight Opponent Money / Status Strip (top-center, borderless!)
var _opp_strip: Control
var _opp_row: HBoxContainer
var _opp_voice_widgets: Dictionary = {}  # pid -> {"wave": _VoiceWaveGlyph, "name_lbl": Label}
var _speaker_rms: Dictionary = {}        # pid -> float (0..1)
var _opp_pulse_tw: Tween = null

# Unmistakable Active Turn Objective Banner (top-center, directly below opponent strip)
var _turn_banner_wrap: CenterContainer
var _turn_banner: PanelContainer
var _turn_banner_marker: _ActiveTurnMarker
var _turn_banner_dia_l: CrooksTheme.ArtDecoDiamond
var _turn_banner_dia_r: CrooksTheme.ArtDecoDiamond
var _turn_banner_lbl: Label
var _turn_banner_tw: Tween = null
var _turn_banner_was_mine := false
var _turn_banner_last_phase := ""

# TAB Live Table Ledger (upper-center, below turn objective banner)
var _tab_ledger: Control
var _tab_cols_row: HBoxContainer
var _tab_ledger_tw: Tween = null
var _tab_held := false
var _last_core: GameCore = null

# Bottom-left borderless self status + tarot hand + deal toast
var _bl_cluster: VBoxContainer
var _cards_row: HBoxContainer
var _card_guide_col: VBoxContainer
var _card_guide_pill: PanelContainer
var _card_guide_title: Label
var _deal_toast_wrap: Control
var _deal_toast_lbl: Label
var _deal_toast_rule_top: TextureRect
var _deal_toast_rule_bot: TextureRect
var _deal_toast_tw: Tween = null
var _fly_layer: Control

# Explicit AI / Handoff decision prompt override
var _handoff_text := ""
var _handoff_accent := CrooksTheme.PARCHMENT

# Minimalist Spectator Mode Bottom Bar
var _is_spectating := false
var _is_network_match := false
var _spectator_bar: Control
var _spectator_view_lbl: Label
var _spectator_skip_row: Control
var _spectator_net_lbl: Label

var _cylinder: RevolverCylinderControl
var _odds_pill: PanelContainer
var _odds_lbl: Label
var _chips_lbl: Label
var _role_lbl: Label
var _delta_anchor: Control

var _displayed_chips := -1
var _target_chips := -1
var _chips_tween: Tween = null
var _cyl_spin_tw: Tween = null
var _last_card_sig := ""
var _last_cards: Array[String] = []

# Center-bottom feathered dark-velvet radial scrim & borderless decision readout
var _center_velvet_scrim: TextureRect
var _center_stack: VBoxContainer
var _peek_panel: PanelContainer
var _peek_row: HBoxContainer
var _peek_glyph: GuideGlyphControl
var _peek_lbl: Label
var _peek_was_visible := false

var _dial_wrap: Control
var _dial_glow: TextureRect
var _dial_glow_tw: Tween = null
var _dial_row: HBoxContainer
var _dia_left: CrooksTheme.ArtDecoDiamond
var _chev_left: CrooksTheme.BrassChevron
var _chev_right: CrooksTheme.BrassChevron
var _dia_right: CrooksTheme.ArtDecoDiamond
var _chev_breathe_tw: Tween = null
var _focus_main_lbl: Label
var _focus_rule: CrooksTheme.ArtDecoDivider
var _focus_sub_lbl: Label
var _whisper_lbl: Label

# Bottom-right keycap dock + tavern social rows ([1]-[5]) + live cooldown sweep bar
var _keycap_dock: VBoxContainer
var _ctx_keycaps_box: VBoxContainer
var _primary_pulse_tw: Tween = null
var _social_divider_row: HBoxContainer
var _social_sep: TextureRect
var _social_row: HBoxContainer
var _emote_row: HBoxContainer
var _social_cd_wrap: Control
var _social_cd_fill: ColorRect
var _social_cd_ratio := 0.0
var _active_keycaps: Dictionary = {}
var _social_caps: Dictionary = {}
var _rent_cap_lbl: Label
var _soc_tag_lbl: Label
var _spectator_switch_lbl: Label
var _spectator_skip_lbl: Label
var _last_sync_args: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _process(dt: float) -> void:
	_voice_anim_t += dt * 11.0
	if _mic_wave != null and _mic_speaking and not _mic_muted:
		_mic_wave.phase = _voice_anim_t
	for pid in _opp_voice_widgets.keys():
		var rms := float(_speaker_rms.get(pid, 0.0))
		if rms > 0.03:
			var w: _VoiceWaveGlyph = _opp_voice_widgets[pid]["wave"]
			if is_instance_valid(w):
				w.phase = _voice_anim_t + float(pid.hash() % 7) * 0.7

func set_local_pid(pid: String) -> void:
	var next_pid := pid if not pid.is_empty() else "p0"
	if next_pid != _local_pid:
		_local_pid = next_pid
		_last_cards.clear()
		_last_card_sig = ""

func _build_ui() -> void:
	_build_corner_scrims()
	_build_top_left()
	_build_opponent_strip()
	_build_turn_objective_banner()
	_build_top_right()
	_build_tab_ledger()
	_build_bottom_left()
	_build_center_bottom()
	_build_bottom_right()
	_build_spectator_bar()
	_build_deal_fx_layer()

func _build_corner_scrims() -> void:
	# Soft invisible radial corner vignettes (NO hard borders, center 60% completely open!)
	var tl := CrooksTheme.make_corner_scrim(Vector2(0.0, 0.0), Vector2(0.92, 0.92), 0.76)
	tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	tl.offset_right = 380
	tl.offset_bottom = 148
	add_child(tl)

	var tr := CrooksTheme.make_corner_scrim(Vector2(1.0, 0.0), Vector2(0.08, 0.92), 0.66)
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -360
	tr.offset_bottom = 110
	add_child(tr)

	var bl := CrooksTheme.make_corner_scrim(Vector2(0.0, 1.0), Vector2(0.92, 0.08), 0.80)
	bl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_right = 430
	bl.offset_top = -246
	add_child(bl)

	var br := CrooksTheme.make_corner_scrim(Vector2(1.0, 1.0), Vector2(0.08, 0.08), 0.78)
	br.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	br.offset_left = -380
	br.offset_top = -280
	add_child(br)

	# Feathered translucent dark-velvet radial scrim behind bottom-center prompt & brass dial (100% borderless!)
	_center_velvet_scrim = CrooksTheme.make_velvet_radial_scrim(CrooksTheme.INK_DEEP, 0.86)
	_center_velvet_scrim.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_center_velvet_scrim.offset_left = -300
	_center_velvet_scrim.offset_right = 300
	_center_velvet_scrim.offset_top = -236
	_center_velvet_scrim.offset_bottom = 0
	_center_velvet_scrim.visible = false
	add_child(_center_velvet_scrim)

func _build_top_left() -> void:
	# Art-Deco Speakeasy typographic header (compact <= 300px wide for clean 1280x720 clearance!)
	var tl := VBoxContainer.new()
	tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	tl.offset_left = 26
	tl.offset_top = 18
	tl.offset_right = 326
	tl.offset_bottom = 104
	tl.add_theme_constant_override("separation", 4)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(top_row)

	_night_lbl = CrooksTheme.make_label(L10n.pick("第 I 夜  ·  1/3 轮", "NIGHT I  ·  ROUND 1/3"), 19, CrooksTheme.BRASS_HOT, false, true)
	_night_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_night_lbl)

	_phase_pill = PanelContainer.new()
	_phase_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_phase_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	_phase_tag_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BRASS_HOT, false, true)
	_phase_tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phase_pill.add_child(_phase_tag_lbl)
	_phase_pill.visible = false
	top_row.add_child(_phase_pill)

	_timer_pill = PanelContainer.new()
	_timer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timer_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	_timer_lbl = CrooksTheme.make_label("", 12, CrooksTheme.BRASS_HOT, true, true)
	_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_pill.add_child(_timer_lbl)
	_timer_pill.visible = false
	top_row.add_child(_timer_pill)

	# Art-Deco left-diamond fading brass hairline underline
	var tl_rule := CrooksTheme.ArtDecoDivider.new(256.0, CrooksTheme.BRASS_GOLD, false, true)
	tl_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl.add_child(tl_rule)

	var rent_row := HBoxContainer.new()
	rent_row.add_theme_constant_override("separation", 7)
	rent_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rent_cap_lbl = CrooksTheme.make_label(L10n.pick("本夜房租", "Rent Due"), 13, CrooksTheme.ASH_MUTED, false, false)
	_rent_cap_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rent_row.add_child(_rent_cap_lbl)

	_rent_amount_lbl = CrooksTheme.make_label("$600", 16, CrooksTheme.BRASS_GOLD, true, true)
	_rent_amount_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rent_row.add_child(_rent_amount_lbl)

	_rent_warn_pill = PanelContainer.new()
	_rent_warn_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rent_warn_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rent_warn_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.BLOOD_DANGER, false))
	_rent_warn_lbl = CrooksTheme.make_label("", 12, CrooksTheme.PARCHMENT, false, true)
	_rent_warn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rent_warn_pill.add_child(_rent_warn_lbl)
	_rent_warn_pill.visible = false
	rent_row.add_child(_rent_warn_pill)
	tl.add_child(rent_row)

func _build_opponent_strip() -> void:
	# Always-visible lightweight borderless Opponent Money/Status Strip along top-center.
	# Width 592px -> at 1280px sits x=344..936 (clean gap from TL 26..326 and TR 962..1254!)
	# Height 40px (y=8..48) gives clean breathing room for the highlighted active opponent pill + role tag.
	_opp_strip = Control.new()
	_opp_strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_opp_strip.offset_left = -296
	_opp_strip.offset_right = 296
	_opp_strip.offset_top = 8
	_opp_strip.offset_bottom = 48
	_opp_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_opp_strip)

	var bg := CrooksTheme.make_fading_bar_bg(CrooksTheme.INK_DEEP, 0.84)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_opp_strip.add_child(bg)

	var bot_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 580.0, 1.0, true, true, 0.50)
	bot_rule.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_rule.offset_top = -1
	bot_rule.offset_bottom = 0
	_opp_strip.add_child(bot_rule)

	_opp_row = HBoxContainer.new()
	_opp_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_opp_row.offset_left = 10
	_opp_row.offset_right = -10
	_opp_row.offset_top = 3
	_opp_row.offset_bottom = -3
	_opp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_opp_row.add_theme_constant_override("separation", 4)
	_opp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_strip.add_child(_opp_row)

func _build_turn_objective_banner() -> void:
	# Sleek high-contrast Top-Center Active Turn Objective Pill (y=54..90, strictly above the central 55% 3D table!)
	_turn_banner_wrap = CenterContainer.new()
	_turn_banner_wrap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_turn_banner_wrap.offset_left = -296
	_turn_banner_wrap.offset_right = 296
	_turn_banner_wrap.offset_top = 54
	_turn_banner_wrap.offset_bottom = 90
	_turn_banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner_wrap.visible = false
	add_child(_turn_banner_wrap)

	_turn_banner = PanelContainer.new()
	_turn_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_turn_banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_turn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner.add_theme_stylebox_override("panel", _make_turn_banner_style(CrooksTheme.BRASS_GOLD, false))
	_turn_banner_wrap.add_child(_turn_banner)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner.add_child(row)

	_turn_banner_marker = _ActiveTurnMarker.new(CrooksTheme.BRASS_HOT, Vector2(9, 10))
	_turn_banner_marker.visible = false
	row.add_child(_turn_banner_marker)

	_turn_banner_dia_l = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_DIM, Vector2(9, 9))
	_turn_banner_dia_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_turn_banner_dia_l)

	_turn_banner_lbl = CrooksTheme.make_label("", 15, CrooksTheme.BRASS_HOT, false, true)
	_turn_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_turn_banner_lbl)

	_turn_banner_dia_r = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(9, 9))
	_turn_banner_dia_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_turn_banner_dia_r.visible = false
	row.add_child(_turn_banner_dia_r)

func _make_turn_banner_style(accent: Color, is_my_turn: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var base_obs := Color(0.055, 0.039, 0.031, 0.90 if is_my_turn else 0.80)
	sb.bg_color = base_obs.lerp(Color(accent.r, accent.g, accent.b, 0.92), 0.11) if is_my_turn else base_obs
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.94) if is_my_turn else Color(accent.r, accent.g, accent.b, 0.48)
	sb.border_width_left = 3 if is_my_turn else 1
	sb.border_width_right = 3 if is_my_turn else 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2 if is_my_turn else 1
	sb.set_corner_radius_all(15)
	if is_my_turn:
		sb.shadow_color = Color(accent.r * 0.48, accent.g * 0.30, accent.b * 0.14, 0.56)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.65)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 15.0 if is_my_turn else 13.0
	sb.content_margin_right = 15.0 if is_my_turn else 13.0
	sb.content_margin_top = 5.0 if is_my_turn else 4.0
	sb.content_margin_bottom = 5.0 if is_my_turn else 4.0
	return sb

func _build_top_right() -> void:
	# Stacked Top-Right VBoxContainer guarantees ZERO overlap between utility keycaps and Mic badge
	var tr_col := VBoxContainer.new()
	tr_col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr_col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr_col.offset_left = -318
	tr_col.offset_right = -26
	tr_col.offset_top = 16
	tr_col.offset_bottom = 108
	tr_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	tr_col.add_theme_constant_override("separation", 8)
	tr_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr_col)

	_util_row = HBoxContainer.new()
	_util_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_util_row.alignment = BoxContainer.ALIGNMENT_END
	_util_row.add_theme_constant_override("separation", 12)
	_util_row.modulate.a = 0.78
	_util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_col.add_child(_util_row)

	for u in [["TAB", L10n.pick("战况", "Stats")], ["F1", L10n.pick("图鉴", "Rules")], ["ESC", L10n.pick("菜单", "Menu")]]:
		var pill := CrooksTheme.make_keycap_row(u[0], u[1], CrooksTheme.BRASS_DIM, false, true)
		pill["cap"].set_meta("_cap_highlight", false)
		_util_row.add_child(pill["row"])
		_util_caps[u[0]] = pill

	# Compact Top-Right Mic Status Badge (cleanly stacked 8px below TAB/F1/ESC)
	_mic_badge = PanelContainer.new()
	_mic_badge.size_flags_horizontal = Control.SIZE_SHRINK_END
	_mic_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_badge.add_theme_stylebox_override("panel", CrooksTheme.make_action_pill_style(CrooksTheme.BRASS_GOLD, false))
	tr_col.add_child(_mic_badge)

	var mrow := HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_END
	mrow.add_theme_constant_override("separation", 7)
	mrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_badge.add_child(mrow)

	_mic_glyph = _HudMicGlyph.new()
	mrow.add_child(_mic_glyph)

	_mic_status_lbl = CrooksTheme.make_label(L10n.pick("麦已开 [M]", "Mic ON [M]"), 12, CrooksTheme.BRASS_GOLD, false, true)
	_mic_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mrow.add_child(_mic_status_lbl)

	_mic_wave = _VoiceWaveGlyph.new()
	mrow.add_child(_mic_wave)

func _build_tab_ledger() -> void:
	# Sleek borderless translucent dark-mahogany & gold-hairline 4-player live ledger (held via TAB)
	# Positioned upper-center cleanly below the turn objective banner
	_tab_ledger = Control.new()
	_tab_ledger.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tab_ledger.offset_left = -308
	_tab_ledger.offset_right = 308
	_tab_ledger.offset_top = 96
	_tab_ledger.offset_bottom = 164
	_tab_ledger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_ledger.visible = false
	_tab_ledger.modulate.a = 0.0
	add_child(_tab_ledger)

	var bg := CrooksTheme.make_fading_bar_bg(CrooksTheme.WOOD_DARK, 0.90)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tab_ledger.add_child(bg)

	var top_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 616.0, 1.0, true, true, 0.76)
	top_rule.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_rule.offset_top = 0
	top_rule.offset_bottom = 1
	_tab_ledger.add_child(top_rule)

	var bot_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 616.0, 1.0, true, true, 0.54)
	bot_rule.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_rule.offset_top = -1
	bot_rule.offset_bottom = 0
	_tab_ledger.add_child(bot_rule)

	_tab_cols_row = HBoxContainer.new()
	_tab_cols_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tab_cols_row.offset_left = 20
	_tab_cols_row.offset_right = -20
	_tab_cols_row.offset_top = 6
	_tab_cols_row.offset_bottom = -6
	_tab_cols_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_cols_row.add_theme_constant_override("separation", 0)
	_tab_cols_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_ledger.add_child(_tab_cols_row)

func _build_bottom_left() -> void:
	# Refined borderless self cluster (strictly <= 374px wide for 1280x720 non-overlap!)
	var bl := VBoxContainer.new()
	bl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bl.offset_left = 26
	bl.offset_right = 400
	bl.offset_top = -222
	bl.offset_bottom = -20
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 10)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bl)
	_bl_cluster = bl

	# Row 1: Fanned physical hand-painted Tarot Cards + crisp 1-line punchy badge beside them
	var cheat_zone := HBoxContainer.new()
	cheat_zone.alignment = BoxContainer.ALIGNMENT_BEGIN
	cheat_zone.add_theme_constant_override("separation", 10)
	cheat_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(cheat_zone)

	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 6)
	_cards_row.size_flags_vertical = Control.SIZE_SHRINK_END
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cheat_zone.add_child(_cards_row)

	_card_guide_col = VBoxContainer.new()
	_card_guide_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card_guide_col.size_flags_vertical = Control.SIZE_SHRINK_END
	_card_guide_col.add_theme_constant_override("separation", 2)
	_card_guide_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_guide_col.visible = false
	cheat_zone.add_child(_card_guide_col)

	_card_guide_pill = PanelContainer.new()
	_card_guide_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_guide_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	_card_guide_title = CrooksTheme.make_label("", 13, CrooksTheme.BRASS_HOT, false, true)
	_card_guide_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card_guide_pill.add_child(_card_guide_title)
	_card_guide_col.add_child(_card_guide_pill)

	# Row 2: Machined Revolver Cylinder + Live Odds Badge + Luminous Cinzel Chips + Dedicated Floating Delta Lane
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 12)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(status_row)

	var cyl_col := VBoxContainer.new()
	cyl_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cyl_col.add_theme_constant_override("separation", 4)
	cyl_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cylinder = RevolverCylinderControl.new()
	_cylinder.custom_minimum_size = Vector2(56, 56)
	cyl_col.add_child(_cylinder)

	_odds_pill = PanelContainer.new()
	_odds_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_odds_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_odds_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	_odds_lbl = CrooksTheme.make_label("1/6", 12, CrooksTheme.BRASS_HOT, true, true)
	_odds_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_odds_pill.add_child(_odds_lbl)
	cyl_col.add_child(_odds_pill)
	status_row.add_child(cyl_col)

	var chips_col := VBoxContainer.new()
	chips_col.alignment = BoxContainer.ALIGNMENT_CENTER
	chips_col.add_theme_constant_override("separation", 2)
	chips_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(chips_col)

	var chips_row := HBoxContainer.new()
	chips_row.add_theme_constant_override("separation", 7)
	chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var seal := TextureRect.new()
		seal.texture = crest_tex
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.custom_minimum_size = Vector2(26, 26)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips_row.add_child(seal)

	_chips_lbl = CrooksTheme.make_label("$1,000", 30, CrooksTheme.BRASS_HOT, true, true)
	_chips_lbl.custom_minimum_size = Vector2(124, 36)
	_chips_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chips_row.add_child(_chips_lbl)

	# Dedicated floating chip-delta lane cleanly to the RIGHT of $1,000 (zero overlap with cards or cylinder!)
	_delta_anchor = Control.new()
	_delta_anchor.custom_minimum_size = Vector2(92, 34)
	_delta_anchor.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_delta_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips_row.add_child(_delta_anchor)
	chips_col.add_child(chips_row)

	_role_lbl = CrooksTheme.make_label("", 13, CrooksTheme.ASH_MUTED, false, true)
	chips_col.add_child(_role_lbl)

func _build_center_bottom() -> void:
	# Borderless AI whisper / handoff decision prompt
	_whisper_lbl = CrooksTheme.make_label("", 17, Color(CrooksTheme.PARCHMENT.r, CrooksTheme.PARCHMENT.g, CrooksTheme.PARCHMENT.b, 0.94), false, true)
	_whisper_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whisper_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_whisper_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_whisper_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_whisper_lbl.offset_left = -260
	_whisper_lbl.offset_right = 260
	_whisper_lbl.offset_top = -54
	_whisper_lbl.offset_bottom = -22
	_whisper_lbl.visible = false
	add_child(_whisper_lbl)

	# Borderless typographic human-turn decision anchor (448px wide -> >=16px gap from BL and >=56px gap from BR at 1280x720!)
	_center_stack = VBoxContainer.new()
	_center_stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_center_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_center_stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center_stack.offset_left = -224
	_center_stack.offset_right = 224
	_center_stack.offset_top = -246
	_center_stack.offset_bottom = -18
	_center_stack.alignment = BoxContainer.ALIGNMENT_END
	_center_stack.add_theme_constant_override("separation", 6)
	_center_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_stack.visible = false
	add_child(_center_stack)

	# Row 1: High-contrast dark-obsidian & gold/crimson/emerald tactical strip when player knows box contents
	_peek_panel = PanelContainer.new()
	_peek_panel.size_flags_horizontal = Control.SIZE_FILL
	_peek_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_panel.visible = false
	_peek_panel.add_theme_stylebox_override("panel", _make_peek_strip_style(CrooksTheme.BRASS_GOLD))
	_center_stack.add_child(_peek_panel)

	_peek_row = HBoxContainer.new()
	_peek_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_peek_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_peek_row.add_theme_constant_override("separation", 10)
	_peek_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_row.visible = false
	_peek_panel.add_child(_peek_row)

	_peek_glyph = GuideGlyphControl.new("GOLD", CrooksTheme.BRASS_GOLD)
	_peek_glyph.custom_minimum_size = Vector2(28, 28)
	_peek_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_peek_row.add_child(_peek_glyph)

	_peek_lbl = CrooksTheme.make_label("", 15, CrooksTheme.PARCHMENT, false, true)
	_peek_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_peek_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_peek_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_peek_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_peek_row.add_child(_peek_lbl)

	# Row 2: Art-Deco diamond-flanked brass dial with smooth color-tiered price glow
	_dial_wrap = Control.new()
	_dial_wrap.custom_minimum_size = Vector2(360, 56)
	_dial_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dial_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_stack.add_child(_dial_wrap)

	_dial_glow = CrooksTheme.make_radial_glow(Color.WHITE, 0.34)
	_dial_glow.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dial_glow.offset_left = -126
	_dial_glow.offset_right = 126
	_dial_glow.offset_top = -34
	_dial_glow.offset_bottom = 34
	_dial_glow.modulate = CrooksTheme.BRASS_GOLD
	_dial_wrap.add_child(_dial_glow)

	_dial_row = HBoxContainer.new()
	_dial_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dial_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dial_row.add_theme_constant_override("separation", 12)
	_dial_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial_wrap.add_child(_dial_row)

	_dia_left = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(10, 10))
	_dia_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chev_left = CrooksTheme.BrassChevron.new(-1, CrooksTheme.BRASS_GOLD, Vector2(20, 26))
	_chev_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chev_left.mouse_filter = Control.MOUSE_FILTER_STOP
	_chev_left.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chev_left.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				action_requested.emit("ADJUST_DEC")
	)
	_focus_main_lbl = CrooksTheme.make_label("$450", 42, CrooksTheme.BRASS_HOT, true, true)
	_focus_main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_focus_main_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_focus_main_lbl.custom_minimum_size = Vector2(174, 48)
	_chev_right = CrooksTheme.BrassChevron.new(1, CrooksTheme.BRASS_GOLD, Vector2(20, 26))
	_chev_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chev_right.mouse_filter = Control.MOUSE_FILTER_STOP
	_chev_right.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chev_right.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				action_requested.emit("ADJUST_INC")
	)
	_dia_right = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(10, 10))
	_dia_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_dial_row.add_child(_dia_left)
	_dial_row.add_child(_chev_left)
	_dial_row.add_child(_focus_main_lbl)
	_dial_row.add_child(_chev_right)
	_dial_row.add_child(_dia_right)

	# Row 3: Art-Deco central diamond hairline divider + crisp subtitle
	_focus_rule = CrooksTheme.ArtDecoDivider.new(256.0, CrooksTheme.BRASS_GOLD, false, false)
	_focus_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_center_stack.add_child(_focus_rule)

	_focus_sub_lbl = CrooksTheme.make_label("", 14, CrooksTheme.PARCHMENT, false, false)
	_focus_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_stack.add_child(_focus_sub_lbl)

func _build_bottom_right() -> void:
	# Separated Primary Turn Action Pills + Quiet [1]-[5] Social Emotes + Live Cooldown Sweep Bar (strictly <= 334px wide!)
	_keycap_dock = VBoxContainer.new()
	_keycap_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_keycap_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keycap_dock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_keycap_dock.offset_left = -360
	_keycap_dock.offset_right = -26
	_keycap_dock.offset_top = -360
	_keycap_dock.offset_bottom = -20
	_keycap_dock.alignment = BoxContainer.ALIGNMENT_END
	_keycap_dock.add_theme_constant_override("separation", 6)
	_keycap_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keycap_dock)

	_ctx_keycaps_box = VBoxContainer.new()
	_ctx_keycaps_box.alignment = BoxContainer.ALIGNMENT_END
	_ctx_keycaps_box.add_theme_constant_override("separation", 7)
	_ctx_keycaps_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_dock.add_child(_ctx_keycaps_box)

	# Distinct brass divider + subtle quiet label visually separating Primary Turn Actions from [1]-[5] Social Emotes
	_social_divider_row = HBoxContainer.new()
	_social_divider_row.alignment = BoxContainer.ALIGNMENT_END
	_social_divider_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_social_divider_row.custom_minimum_size = Vector2(0, 18)
	_social_divider_row.add_theme_constant_override("separation", 8)
	_social_divider_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_social_divider_row.visible = false
	_keycap_dock.add_child(_social_divider_row)

	_social_sep = CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 184.0, 1.0, true, false, 0.52)
	_social_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_social_divider_row.add_child(_social_sep)

	_soc_tag_lbl = CrooksTheme.make_label(L10n.pick("酒馆互动", "Emotes"), 11, CrooksTheme.ASH_MUTED, false, false)
	_soc_tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_soc_tag_lbl.modulate.a = 0.72
	_social_divider_row.add_child(_soc_tag_lbl)

	# Row 1: Paid Tavern Emotes ([1] Drink -$20, [2] Cigar -$20) — quieter secondary styling
	_social_row = HBoxContainer.new()
	_social_row.alignment = BoxContainer.ALIGNMENT_END
	_social_row.add_theme_constant_override("separation", 9)
	_social_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_social_row.visible = false
	_keycap_dock.add_child(_social_row)

	for spec in [
		{"id": "DRINK", "key": "1", "label": L10n.pick("豪饮 -$%d", "Drink -$%d", [GameCore.DRINK_COST]), "accent": CrooksTheme.BRASS_DIM},
		{"id": "SMOKE", "key": "2", "label": L10n.pick("抽雪茄 -$%d", "Cigar -$%d", [GameCore.SMOKE_COST]), "accent": CrooksTheme.BRASS_DIM},
	]:
		var entry := CrooksTheme.make_keycap_row(str(spec["key"]), str(spec["label"]), spec["accent"], false, true)
		entry["cap"].set_meta("_cap_highlight", false)
		entry["action_lbl"].add_theme_font_size_override("font_size", 12)
		var sid := str(spec["id"])
		var rctrl: Control = entry["row"]
		rctrl.mouse_filter = Control.MOUSE_FILTER_STOP
		rctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rctrl.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					action_requested.emit(sid)
		)
		_social_row.add_child(rctrl)
		_social_caps[sid] = entry

	# Row 2: Free Viral Social Emotes ([3] Slam, [4] Laugh, [5] Flip Coin) — quieter secondary styling
	_emote_row = HBoxContainer.new()
	_emote_row.alignment = BoxContainer.ALIGNMENT_END
	_emote_row.add_theme_constant_override("separation", 8)
	_emote_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emote_row.visible = false
	_keycap_dock.add_child(_emote_row)

	for spec in [
		{"id": "SLAM_POINT", "key": "3", "label": L10n.pick("拍桌", "Slam"), "accent": CrooksTheme.BRASS_DIM},
		{"id": "LAUGH", "key": "4", "label": L10n.pick("狂笑", "Laugh"), "accent": CrooksTheme.BRASS_DIM},
		{"id": "COIN_FLIP", "key": "5", "label": L10n.pick("抛筹码", "Flip"), "accent": CrooksTheme.BRASS_DIM},
	]:
		var entry := CrooksTheme.make_keycap_row(str(spec["key"]), str(spec["label"]), spec["accent"], false, true)
		entry["cap"].set_meta("_cap_highlight", false)
		entry["action_lbl"].add_theme_font_size_override("font_size", 12)
		var sid := str(spec["id"])
		var rctrl: Control = entry["row"]
		rctrl.mouse_filter = Control.MOUSE_FILTER_STOP
		rctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rctrl.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					action_requested.emit(sid)
		)
		_emote_row.add_child(rctrl)
		_social_caps[sid] = entry

	# Sleek live horizontal brass cooldown sweep bar below Drink/Smoke
	_social_cd_wrap = Control.new()
	_social_cd_wrap.custom_minimum_size = Vector2(SOCIAL_CD_BAR_W, 4)
	_social_cd_wrap.size_flags_horizontal = Control.SIZE_SHRINK_END
	_social_cd_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_social_cd_wrap.visible = false
	_keycap_dock.add_child(_social_cd_wrap)

	var cd_track := ColorRect.new()
	cd_track.color = Color(CrooksTheme.WOOD_DARK.r, CrooksTheme.WOOD_DARK.g, CrooksTheme.WOOD_DARK.b, 0.85)
	cd_track.position = Vector2.ZERO
	cd_track.size = Vector2(SOCIAL_CD_BAR_W, 3.0)
	cd_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_social_cd_wrap.add_child(cd_track)

	_social_cd_fill = ColorRect.new()
	_social_cd_fill.color = CrooksTheme.BRASS_HOT
	_social_cd_fill.position = Vector2(SOCIAL_CD_BAR_W, 0.0)
	_social_cd_fill.size = Vector2(0.0, 3.0)
	_social_cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_social_cd_wrap.add_child(_social_cd_fill)

func _build_spectator_bar() -> void:
	# Sleek minimal bottom spectator bar (no heavy borders!)
	_spectator_bar = Control.new()
	_spectator_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_spectator_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_spectator_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_spectator_bar.offset_left = -310
	_spectator_bar.offset_right = 310
	_spectator_bar.offset_top = -62
	_spectator_bar.offset_bottom = -20
	_spectator_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spectator_bar.visible = false
	add_child(_spectator_bar)

	var bg := CrooksTheme.make_fading_bar_bg(CrooksTheme.INK_DEEP, 0.80)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spectator_bar.add_child(bg)

	var top_hr := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 600.0, 1.0, true, true, 0.56)
	top_hr.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_hr.offset_top = 0
	top_hr.offset_bottom = 1
	_spectator_bar.add_child(top_hr)

	var bot_hr := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 600.0, 1.0, true, true, 0.42)
	bot_hr.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_hr.offset_top = -1
	bot_hr.offset_bottom = 0
	_spectator_bar.add_child(bot_hr)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spectator_bar.add_child(row)

	_spectator_view_lbl = CrooksTheme.make_label(L10n.pick("观战模式  ·  视角: 全局赌桌", "SPECTATING  ·  View: Full Table"), 15, CrooksTheme.BRASS_HOT, false, true)
	_spectator_view_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_spectator_view_lbl)

	var sep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.42)
	sep.custom_minimum_size = Vector2(1, 22)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sep)

	var sw_k := CrooksTheme.make_keycap_row("A / D", L10n.pick("切换视角", "Switch View"), CrooksTheme.BRASS_GOLD, false, true)
	_spectator_switch_lbl = sw_k.get("action_lbl")
	row.add_child(sw_k["row"])
	var sk_k := CrooksTheme.make_keycap_row("SPACE", L10n.pick("跳过并结算", "Skip to End"), CrooksTheme.BRASS_HOT, true, true)
	_spectator_skip_row = sk_k["row"]
	_spectator_skip_lbl = sk_k.get("action_lbl")
	row.add_child(_spectator_skip_row)
	_spectator_net_lbl = CrooksTheme.make_label(L10n.pick("联机观战中 · 自由环视牌桌", "Spectating Live · Look Around Freely"), 13, CrooksTheme.ASH_MUTED, false, false)
	_spectator_net_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_spectator_net_lbl.visible = false
	row.add_child(_spectator_net_lbl)

func _build_deal_fx_layer() -> void:
	# Dedicated flying tarot card + transient deal callout layer
	_fly_layer = Control.new()
	_fly_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fly_layer)

	_deal_toast_wrap = Control.new()
	_deal_toast_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_deal_toast_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_deal_toast_wrap.offset_left = 26
	_deal_toast_wrap.offset_right = 336
	_deal_toast_wrap.offset_top = -270
	_deal_toast_wrap.offset_bottom = -234
	_deal_toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deal_toast_wrap.visible = false
	_deal_toast_wrap.modulate.a = 0.0
	add_child(_deal_toast_wrap)

	var tbg := CrooksTheme.make_fading_bar_bg(CrooksTheme.WOOD_DARK, 0.86)
	tbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deal_toast_wrap.add_child(tbg)

	_deal_toast_rule_top = CrooksTheme.make_fading_rule(CrooksTheme.BRASS_HOT, 300.0, 1.0, false, true, 0.72)
	_deal_toast_rule_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_deal_toast_rule_top.offset_top = 0
	_deal_toast_rule_top.offset_bottom = 1
	_deal_toast_wrap.add_child(_deal_toast_rule_top)

	_deal_toast_rule_bot = CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 300.0, 1.0, false, true, 0.45)
	_deal_toast_rule_bot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_deal_toast_rule_bot.offset_top = -1
	_deal_toast_rule_bot.offset_bottom = 0
	_deal_toast_wrap.add_child(_deal_toast_rule_bot)

	_deal_toast_lbl = CrooksTheme.make_label("", 14, CrooksTheme.BRASS_HOT, false, true)
	_deal_toast_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deal_toast_lbl.offset_left = 12
	_deal_toast_lbl.offset_right = -10
	_deal_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_deal_toast_wrap.add_child(_deal_toast_lbl)

func reset_state() -> void:
	_displayed_chips = -1
	_target_chips = -1
	_last_card_sig = ""
	_last_cards.clear()
	_last_core = null
	_tab_held = false
	_social_cd_ratio = 0.0
	_handoff_text = ""
	_is_spectating = false
	_is_network_match = false
	_last_timer_sec = -1
	_speaker_rms.clear()
	_turn_banner_was_mine = false
	_turn_banner_last_phase = ""
	_peek_was_visible = false
	if _turn_banner_tw != null and _turn_banner_tw.is_valid():
		_turn_banner_tw.kill()
	if _turn_banner_wrap != null:
		_turn_banner_wrap.visible = false
		_turn_banner_wrap.offset_top = 54
		_turn_banner_wrap.offset_bottom = 90
	if _turn_banner != null:
		_turn_banner.scale = Vector2.ONE
		_turn_banner.modulate = Color.WHITE
	if _opp_pulse_tw != null and _opp_pulse_tw.is_valid():
		_opp_pulse_tw.kill()
	if _primary_pulse_tw != null and _primary_pulse_tw.is_valid():
		_primary_pulse_tw.kill()
	if _timer_pulse_tw != null and _timer_pulse_tw.is_valid():
		_timer_pulse_tw.kill()
	if _timer_pill != null:
		_timer_pill.visible = false
		_timer_pill.modulate.a = 1.0
		_timer_pill.scale = Vector2.ONE
	if _chips_tween != null and _chips_tween.is_valid():
		_chips_tween.kill()
	if _cyl_spin_tw != null and _cyl_spin_tw.is_valid():
		_cyl_spin_tw.kill()
	if _cylinder != null:
		_cylinder.scale = Vector2.ONE
		_cylinder.modulate = Color.WHITE
	if _rent_pulse_tw != null and _rent_pulse_tw.is_valid():
		_rent_pulse_tw.kill()
	if _tab_ledger_tw != null and _tab_ledger_tw.is_valid():
		_tab_ledger_tw.kill()
	if _dial_glow_tw != null and _dial_glow_tw.is_valid():
		_dial_glow_tw.kill()
	if _deal_toast_tw != null and _deal_toast_tw.is_valid():
		_deal_toast_tw.kill()
	_clear_deal_fx()
	_set_chevron_breathe(false)
	_rent_amount_lbl.modulate.a = 1.0
	_rent_warn_pill.modulate.a = 1.0
	_tab_ledger.visible = false
	_tab_ledger.modulate.a = 0.0
	_social_cd_wrap.visible = false
	_cylinder.set_danger_pulse(false)
	set_spectator_mode(false)

func _clear_deal_fx() -> void:
	if _deal_toast_tw != null and _deal_toast_tw.is_valid():
		_deal_toast_tw.kill()
	if _deal_toast_wrap != null:
		_deal_toast_wrap.visible = false
		_deal_toast_wrap.modulate.a = 0.0
	if _fly_layer != null:
		for ch in _fly_layer.get_children():
			_fly_layer.remove_child(ch)
			ch.queue_free()

func pulse_cylinder_spin() -> void:
	if _cylinder == null:
		return
	if _cyl_spin_tw != null and _cyl_spin_tw.is_valid():
		_cyl_spin_tw.kill()
	if not is_inside_tree():
		_cylinder.pulse_spin()
		return
	if _cylinder._spin_tween != null and _cylinder._spin_tween.is_valid():
		_cylinder._spin_tween.kill()
	var chambers := maxi(1, _cylinder.total_chambers)
	var step := TAU / float(chambers)
	var start_ang: float = _cylinder._spin_angle
	# Multi-revolution mechanical ratchet spin (~2.33 revs) snapping crisply onto an exact chamber detent
	var raw_target := start_ang + TAU * 2.0 + step * 2.0
	var snapped_target := roundf(raw_target / step) * step
	_cylinder.pivot_offset = _cylinder.size * 0.5
	_cyl_spin_tw = create_tween()
	_cyl_spin_tw.set_parallel(true)
	_cyl_spin_tw.tween_method(
		func(a: float) -> void:
			if is_instance_valid(_cylinder):
				_cylinder._spin_angle = a
				_cylinder.queue_redraw(),
		start_ang,
		snapped_target + step * 0.14,
		0.40
	).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_cyl_spin_tw.tween_property(_cylinder, "scale", Vector2(1.09, 1.09), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cyl_spin_tw.tween_property(_cylinder, "scale", Vector2.ONE, 0.28).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_cyl_spin_tw.tween_property(_cylinder, "modulate", Color(1.22, 1.12, 0.92, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cyl_spin_tw.tween_property(_cylinder, "modulate", Color.WHITE, 0.34).set_delay(0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Crisp final mechanical pawl detent lock-in
	_cyl_spin_tw.chain().tween_method(
		func(a: float) -> void:
			if is_instance_valid(_cylinder):
				_cylinder._spin_angle = a
				_cylinder.queue_redraw(),
		snapped_target + step * 0.14,
		snapped_target,
		0.09
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func set_social_cooldown_progress(remaining_ratio: float) -> void:
	var r := clampf(remaining_ratio, 0.0, 1.0)
	_social_cd_ratio = r
	var show_bar := _social_row.visible and r > 0.005
	_social_cd_wrap.visible = show_bar
	if show_bar:
		var fill_w := SOCIAL_CD_BAR_W * r
		_social_cd_fill.position.x = SOCIAL_CD_BAR_W - fill_w
		_social_cd_fill.size.x = fill_w
		_social_cd_fill.color = CrooksTheme.BRASS_GOLD.lerp(CrooksTheme.BRASS_HOT, r)

## Update compact Top-Right Mic Status Badge (continuous ON/OFF [M] default, with optional PTT fallback)
func set_mic_status(mode: String, muted: bool, speaking: bool, rms: float = 0.0) -> void:
	_mic_mode = mode
	_mic_muted = muted
	_mic_speaking = speaking
	_mic_rms = clampf(rms, 0.0, 1.0)
	if _mic_badge == null:
		return
	_mic_glyph.muted = muted
	_mic_glyph.speaking = speaking
	_mic_glyph.level = _mic_rms
	_mic_wave.level = 0.0 if (muted or not speaking) else maxf(0.28, _mic_rms)

	var is_ptt := (mode == "ptt")
	if muted:
		_mic_status_lbl.text = L10n.pick("麦已关 [M]", "Mic OFF [M]")
		_mic_status_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
		_mic_badge.add_theme_stylebox_override("panel", CrooksTheme.make_action_pill_style(CrooksTheme.BLOOD_DANGER, true))
	elif speaking:
		_mic_status_lbl.text = L10n.pick("通话中 [V]", "Talking [V]") if is_ptt else L10n.pick("麦已开 [M]", "Mic ON [M]")
		_mic_status_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		_mic_badge.add_theme_stylebox_override("panel", CrooksTheme.make_action_pill_style(CrooksTheme.FELT_SAFE, true))
	elif is_ptt:
		_mic_status_lbl.text = L10n.pick("按住 [V] 说话", "Hold [V] Talk")
		_mic_status_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
		_mic_badge.add_theme_stylebox_override("panel", CrooksTheme.make_action_pill_style(CrooksTheme.BRASS_DIM, false))
	else:
		_mic_status_lbl.text = L10n.pick("麦已开 [M]", "Mic ON [M]")
		_mic_status_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
		_mic_badge.add_theme_stylebox_override("panel", CrooksTheme.make_action_pill_style(CrooksTheme.BRASS_GOLD, false))

## Animate speaking soundwave + emerald/brass highlight next to opponent name in top strip
func set_speaker_voice_level(pid: String, rms: float) -> void:
	var clamped := clampf(rms, 0.0, 1.0)
	_speaker_rms[pid] = clamped
	if _opp_voice_widgets.has(pid):
		var entry: Dictionary = _opp_voice_widgets[pid]
		var wave: _VoiceWaveGlyph = entry["wave"]
		var nlbl: Label = entry["name_lbl"]
		var base_col: Color = entry["base_col"]
		if is_instance_valid(wave):
			wave.level = clamped
			wave.visible = clamped > 0.03
		if is_instance_valid(nlbl):
			nlbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE if clamped > 0.05 else base_col)

## Show/hide online multiplayer turn countdown badge in top-left header
func set_turn_timer(remaining_sec: float, total_sec: float) -> void:
	update_turn_timer(0.0 if total_sec <= 0.0 else remaining_sec)

## Lightweight top-left countdown & <5s urgent crimson pulse update (no full sync_from_core needed)
func update_turn_timer(remaining_sec: float) -> void:
	if _timer_pill == null:
		return
	if remaining_sec <= 0.0:
		_timer_pill.visible = false
		_last_timer_sec = -1
		if _timer_pulse_tw != null and _timer_pulse_tw.is_valid():
			_timer_pulse_tw.kill()
		_timer_pill.modulate.a = 1.0
		_timer_pill.scale = Vector2.ONE
		return
	_timer_pill.visible = true
	var secs := ceili(remaining_sec)
	var urgent := remaining_sec < 5.0
	_timer_lbl.text = "%ds" % secs
	_timer_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if urgent else CrooksTheme.BRASS_HOT)
	_timer_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BLOOD_DANGER if urgent else CrooksTheme.BRASS_GOLD))
	if urgent:
		if is_inside_tree() and (_timer_pulse_tw == null or not _timer_pulse_tw.is_valid()):
			_timer_pill.pivot_offset = _timer_pill.size * 0.5
			_timer_pulse_tw = create_tween().set_loops()
			_timer_pulse_tw.tween_property(_timer_pill, "modulate:a", 0.58, 0.34).set_trans(Tween.TRANS_SINE)
			_timer_pulse_tw.parallel().tween_property(_timer_pill, "scale", Vector2(1.08, 1.08), 0.34).set_trans(Tween.TRANS_SINE)
			_timer_pulse_tw.tween_property(_timer_pill, "modulate:a", 1.0, 0.34).set_trans(Tween.TRANS_SINE)
			_timer_pulse_tw.parallel().tween_property(_timer_pill, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_SINE)
	else:
		if _timer_pulse_tw != null and _timer_pulse_tw.is_valid():
			_timer_pulse_tw.kill()
		_timer_pill.modulate.a = 1.0
		_timer_pill.scale = Vector2.ONE
	_last_timer_sec = secs

func set_network_match(is_network: bool) -> void:
	_is_network_match = is_network
	_refresh_spectator_bar()

func _refresh_spectator_bar() -> void:
	if _spectator_skip_row != null:
		_spectator_skip_row.visible = not _is_network_match
	if _spectator_net_lbl != null:
		_spectator_net_lbl.visible = _is_network_match

func update_ledger(core: GameCore) -> void:
	_last_core = core
	update_opponent_strip(core)
	if _tab_ledger != null and _tab_ledger.visible:
		_rebuild_tab_ledger()

func _make_opp_active_pill_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(CrooksTheme.WOOD_DARK.r, accent.r, 0.24),
		lerpf(CrooksTheme.WOOD_DARK.g, accent.g, 0.24),
		lerpf(CrooksTheme.WOOD_DARK.b, accent.b, 0.24),
		0.94
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.94)
	sb.border_width_left = 2
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(accent.r * 0.45, accent.g * 0.30, accent.b * 0.14, 0.52)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 1)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb

func _make_opp_idle_pill_style() -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb

func update_opponent_strip(core: GameCore) -> void:
	if _opp_row == null or core == null:
		return
	if _opp_pulse_tw != null and _opp_pulse_tw.is_valid():
		_opp_pulse_tw.kill()
	for ch in _opp_row.get_children():
		_opp_row.remove_child(ch)
		ch.queue_free()
	_opp_voice_widgets.clear()
	var opps: Array = []
	for p in core.players:
		if str(p.get("id", "")) != _local_pid:
			opps.append(p)
	if opps.is_empty():
		_opp_strip.visible = false
		return
	_opp_strip.visible = true

	var active_pid := ""
	var active_role_tag := ""
	var active_accent := CrooksTheme.BRASS_HOT
	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			active_pid = core.merchant_id
			active_role_tag = L10n.pick("坐庄", "DEAL")
			active_accent = CrooksTheme.BRASS_HOT
		"BUYER_DECISION":
			active_pid = core.current_buyer_id
			active_role_tag = L10n.pick("思考中", "THINK")
			active_accent = CrooksTheme.BRASS_GOLD
		"SNIPE_TARGET":
			active_pid = core.snipe_shooter_id
			active_role_tag = L10n.pick("瞄准", "AIM")
			active_accent = CrooksTheme.BLOOD_DANGER
		"ROULETTE":
			active_pid = core.roulette_target_id
			active_role_tag = L10n.pick("开枪", "SHOT")
			active_accent = CrooksTheme.BLOOD_DANGER

	var active_marker_ref: Control = null

	for i in range(opps.size()):
		var p: Dictionary = opps[i]
		var pid: String = str(p.get("id", ""))
		var alive: bool = bool(p.get("alive", false))
		var is_active: bool = alive and pid == active_pid
		var is_merch: bool = alive and pid == core.merchant_id
		var chips: int = int(p.get("chips", 0))
		var short_rent: bool = alive and chips < core.rent_amount
		var rem: int = maxi(1, int(p.get("total_chambers", 6)) - int(p.get("shots_fired", 0)))
		var cur_rms := float(_speaker_rms.get(pid, 0.0))

		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.size_flags_stretch_ratio = 1.38 if is_active else 0.88
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", _make_opp_active_pill_style(active_accent) if is_active else _make_opp_idle_pill_style())
		if not alive:
			pill.modulate.a = 0.42
		elif not is_active:
			pill.modulate.a = 0.80

		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 4)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(line)

		if is_active:
			var marker := _ActiveTurnMarker.new(active_accent, Vector2(8, 9))
			line.add_child(marker)
			active_marker_ref = marker

		if is_merch:
			var cr := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT if is_active else CrooksTheme.BRASS_GOLD, Vector2(12, 10))
			cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(cr)

		var raw_name := L10n.player_name(p)
		var max_len := 10 if L10n.is_en() else 6
		var disp_name := raw_name if raw_name.length() <= max_len else (raw_name.substr(0, max_len - 1) + "…")
		var base_name_col := CrooksTheme.ASH_MUTED if not alive else (CrooksTheme.BRASS_HOT if is_active else CrooksTheme.PARCHMENT)
		var nlbl := CrooksTheme.make_label(disp_name, 13, CrooksTheme.FELT_SAFE if cur_rms > 0.05 else base_name_col, false, is_active or cur_rms > 0.05)
		nlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(nlbl)

		var wave := _VoiceWaveGlyph.new()
		wave.level = cur_rms
		wave.visible = cur_rms > 0.03
		line.add_child(wave)
		_opp_voice_widgets[pid] = {"wave": wave, "name_lbl": nlbl, "base_col": base_name_col}

		if alive:
			var clbl := CrooksTheme.make_label(
				CrooksTheme.format_dollars(chips),
				13 if is_active else 14,
				CrooksTheme.BLOOD_DANGER if short_rent else (CrooksTheme.BRASS_HOT if is_active else CrooksTheme.BRASS_GOLD),
				true,
				true
			)
			clbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(clbl)

			var olbl := CrooksTheme.make_label(
				GameCore.get_odds_text(p),
				11 if is_active else 12,
				CrooksTheme.BLOOD_DANGER if rem <= 2 else (CrooksTheme.PARCHMENT if is_active else CrooksTheme.ASH_MUTED),
				true,
				rem <= 2 or is_active
			)
			olbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(olbl)

			if is_active and not active_role_tag.is_empty():
				var rpill := PanelContainer.new()
				rpill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				rpill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var rsb := CrooksTheme.make_badge_pill_style(active_accent)
				rsb.content_margin_left = 5.0
				rsb.content_margin_right = 5.0
				rsb.content_margin_top = 1.0
				rsb.content_margin_bottom = 1.0
				rpill.add_theme_stylebox_override("panel", rsb)
				var rlbl := CrooksTheme.make_label(active_role_tag, 10, CrooksTheme.PARCHMENT if active_accent == CrooksTheme.BLOOD_DANGER else CrooksTheme.BRASS_HOT, false, true)
				rlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				rpill.add_child(rlbl)
				line.add_child(rpill)
		else:
			var out_lbl := CrooksTheme.make_label(L10n.pick("已出局", "OUT"), 11, CrooksTheme.BLOOD_DANGER, false, false)
			out_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(out_lbl)

		_opp_row.add_child(pill)
		if i < opps.size() - 1:
			var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.36)
			vsep.custom_minimum_size = Vector2(1, 22)
			vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_opp_row.add_child(vsep)

	if active_marker_ref != null and is_inside_tree():
		_opp_pulse_tw = create_tween().set_loops()
		_opp_pulse_tw.tween_property(active_marker_ref, "modulate:a", 0.38, 0.55).set_trans(Tween.TRANS_SINE)
		_opp_pulse_tw.tween_property(active_marker_ref, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

func set_handoff_prompt(text: String, accent: Color = CrooksTheme.PARCHMENT) -> void:
	_handoff_text = text
	_handoff_accent = accent
	if not _center_stack.visible:
		_whisper_lbl.visible = not text.is_empty()
		_whisper_lbl.text = text
		_whisper_lbl.add_theme_color_override("font_color", accent)
		_center_velvet_scrim.visible = _center_stack.visible or _whisper_lbl.visible
		if not text.is_empty() and is_inside_tree():
			CrooksTheme.pop_control(_whisper_lbl, 1.05, 0.14)

func clear_handoff_prompt() -> void:
	_handoff_text = ""
	_handoff_accent = CrooksTheme.PARCHMENT

func set_spectator_mode(enabled: bool, view_label: String = "") -> void:
	_is_spectating = enabled
	if enabled:
		_clear_deal_fx()
	if _spectator_bar != null:
		_spectator_bar.visible = enabled
		_refresh_spectator_bar()
	if _spectator_view_lbl != null:
		var lbl := view_label if not view_label.is_empty() else L10n.pick("全局赌桌", "Full Table")
		_spectator_view_lbl.text = L10n.pick("观战模式  ·  视角: %s", "SPECTATING  ·  View: %s", [lbl])
	if _bl_cluster != null:
		_bl_cluster.visible = not enabled
	if _keycap_dock != null:
		_keycap_dock.visible = not enabled
	if _whisper_lbl != null:
		_whisper_lbl.offset_top = -102 if enabled else -54
		_whisper_lbl.offset_bottom = -70 if enabled else -22
	if enabled and _spectator_view_lbl != null and is_inside_tree():
		CrooksTheme.pop_control(_spectator_view_lbl, 1.05, 0.12)

## Animates a newly dealt tarot cheat card gliding from table-center into the bottom-left hand
## with a golden arrival glint + clean transient deal callout toast!
func play_card_deal_animation(card_type: String) -> void:
	if _is_spectating:
		return
	var is_peek := (card_type == "PEEK")
	var accent := CrooksTheme.BRASS_HOT if is_peek else CrooksTheme.BLOOD_DANGER
	var toast_txt := L10n.pick("获得千术牌 · 偷窥镜 [F]", "Cheat Card · Peek Glass [F]") if is_peek else L10n.pick("获得千术牌 · 掉包计 [F]", "Cheat Card · Sleight Swap [F]")

	# 1. Transient minimalist deal toast
	if _deal_toast_tw != null and _deal_toast_tw.is_valid():
		_deal_toast_tw.kill()
	_deal_toast_lbl.text = toast_txt
	_deal_toast_lbl.add_theme_color_override("font_color", accent)
	_deal_toast_wrap.visible = true
	if is_inside_tree():
		_deal_toast_wrap.modulate.a = 0.0
		_deal_toast_tw = create_tween()
		_deal_toast_tw.tween_property(_deal_toast_wrap, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_deal_toast_tw.tween_interval(2.5)
		_deal_toast_tw.tween_property(_deal_toast_wrap, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_deal_toast_tw.tween_callback(func() -> void: _deal_toast_wrap.visible = false)
	else:
		_deal_toast_wrap.modulate.a = 1.0

	# 2. Smoothly gliding tarot card from table-center to bottom-left hand slot
	if not is_inside_tree() or _fly_layer == null:
		return
	var vp_sz := get_viewport_rect().size
	if vp_sz.x <= 10.0 or vp_sz.y <= 10.0:
		return

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = Vector2(62, 86)
	card.pivot_offset = Vector2(31, 43)
	var sb := StyleBoxFlat.new()
	sb.bg_color = CrooksTheme.WOOD_DARK
	sb.border_color = CrooksTheme.BRASS_HOT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.75)
	sb.shadow_size = 12
	sb.set_content_margin_all(2)
	card.add_theme_stylebox_override("panel", sb)

	var art := TextureRect.new()
	art.texture = CrooksTheme.load_tex(CrooksTheme.TEX_CARD_PEEK if is_peek else CrooksTheme.TEX_CARD_SWAP)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(art)
	_fly_layer.add_child(card)

	var start_pos := Vector2(vp_sz.x * 0.5 - 31.0, vp_sz.y * 0.52 - 43.0)
	var hand_rect := _cards_row.get_global_rect()
	var end_pos := hand_rect.position if hand_rect.size.x > 10.0 else Vector2(28.0, vp_sz.y - 210.0)
	card.position = start_pos
	card.scale = Vector2(1.30, 1.30)
	card.rotation_degrees = 14.0
	card.modulate.a = 0.0

	var tw := card.create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "position", end_pos, 0.52).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(card, "scale", Vector2.ONE, 0.52).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "rotation_degrees", -4.5, 0.52).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(_cards_row):
			CrooksTheme.pop_control(_cards_row, 1.10, 0.18)
	)
	tw.tween_property(card, "modulate", Color(1.5, 1.38, 1.08, 0.0), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(card.queue_free)

func set_tab_held(held: bool) -> void:
	_tab_held = held
	_util_row.modulate.a = 1.0 if held else 0.78
	if held and _util_caps.has("TAB"):
		CrooksTheme.press_keycap(_util_caps["TAB"]["cap"], CrooksTheme.BRASS_GOLD)

	if _tab_ledger_tw != null and _tab_ledger_tw.is_valid():
		_tab_ledger_tw.kill()

	if held:
		_rebuild_tab_ledger()
		_tab_ledger.visible = true
		if is_inside_tree():
			_tab_ledger.offset_top = 90
			_tab_ledger.offset_bottom = 158
			_tab_ledger_tw = create_tween().set_parallel(true)
			_tab_ledger_tw.tween_property(_tab_ledger, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tab_ledger_tw.tween_property(_tab_ledger, "offset_top", 96.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tab_ledger_tw.tween_property(_tab_ledger, "offset_bottom", 164.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_tab_ledger.modulate.a = 1.0
	else:
		if not _tab_ledger.visible:
			return
		if is_inside_tree():
			_tab_ledger_tw = create_tween().set_parallel(true)
			_tab_ledger_tw.tween_property(_tab_ledger, "modulate:a", 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_tab_ledger_tw.tween_property(_tab_ledger, "offset_top", 92.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_tab_ledger_tw.tween_property(_tab_ledger, "offset_bottom", 160.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_tab_ledger_tw.chain().tween_callback(func() -> void:
				_tab_ledger.visible = false
				_tab_ledger.offset_top = 96
				_tab_ledger.offset_bottom = 164
			)
		else:
			_tab_ledger.visible = false
			_tab_ledger.modulate.a = 0.0

func _rebuild_tab_ledger() -> void:
	for ch in _tab_cols_row.get_children():
		ch.queue_free()
	if _last_core == null or _last_core.players.is_empty():
		return

	var n := _last_core.players.size()
	for i in range(n):
		var p: Dictionary = _last_core.players[i]
		var alive: bool = bool(p.get("alive", false))
		var is_local: bool = str(p.get("id", "")) == _local_pid
		var is_dealer: bool = alive and str(p.get("id", "")) == _last_core.merchant_id
		var chips := int(p.get("chips", 0))
		var short_rent := alive and chips < _last_core.rent_amount
		var rem := maxi(1, int(p.get("total_chambers", 6)) - int(p.get("shots_fired", 0)))

		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_theme_constant_override("separation", 3)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

		# Top row: Dealer Crown + Player Name
		var name_row := HBoxContainer.new()
		name_row.alignment = BoxContainer.ALIGNMENT_CENTER
		name_row.add_theme_constant_override("separation", 5)
		name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_dealer:
			var crown := CrooksTheme.ArtDecoCrown.new(CrooksTheme.BRASS_HOT, Vector2(14, 12))
			crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			name_row.add_child(crown)

		var name_col := CrooksTheme.ASH_MUTED if not alive else (CrooksTheme.BRASS_HOT if is_local else CrooksTheme.PARCHMENT)
		var pname := str(p.get("name", ""))
		var nlbl := CrooksTheme.make_label(pname, 13, name_col, false, true)
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if not alive:
			nlbl.modulate.a = 0.65
		name_row.add_child(nlbl)
		cell.add_child(name_row)

		# Bottom row: Chips + Cylinder Odds OR Out Stamp
		var stat_row := HBoxContainer.new()
		stat_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stat_row.add_theme_constant_override("separation", 7)
		stat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if alive:
			var clbl := CrooksTheme.make_label(
				CrooksTheme.format_dollars(chips),
				15,
				CrooksTheme.BLOOD_DANGER if short_rent else CrooksTheme.BRASS_GOLD,
				true,
				true
			)
			clbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			stat_row.add_child(clbl)

			var odds_acc := CrooksTheme.BLOOD_DANGER if rem <= 2 else CrooksTheme.BRASS_DIM
			var opill := PanelContainer.new()
			opill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			opill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			opill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(odds_acc))
			var olbl := CrooksTheme.make_label(GameCore.get_odds_text(p), 11, CrooksTheme.BLOOD_DANGER if rem <= 2 else CrooksTheme.PARCHMENT, true, true)
			opill.add_child(olbl)
			stat_row.add_child(opill)
		else:
			var out_pill := PanelContainer.new()
			out_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			out_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			out_pill.add_theme_stylebox_override("panel", CrooksTheme.make_wax_seal_badge_style(CrooksTheme.BLOOD_DANGER, false))
			var out_lbl := CrooksTheme.make_label(L10n.pick("已出局", "OUT"), 11, CrooksTheme.PARCHMENT, false, true)
			out_pill.add_child(out_lbl)
			stat_row.add_child(out_pill)
		cell.add_child(stat_row)
		_tab_cols_row.add_child(cell)

		if i < n - 1:
			var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_GOLD, 0.34)
			vsep.custom_minimum_size = Vector2(1, 44)
			vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_tab_cols_row.add_child(vsep)

func flash_utility_key(key_name: String) -> void:
	if _util_caps.has(key_name):
		if _util_row.has_meta("_util_tw"):
			var prev: Tween = _util_row.get_meta("_util_tw")
			if prev != null and prev.is_valid():
				prev.kill()
		var tw := _util_row.create_tween()
		_util_row.set_meta("_util_tw", tw)
		_util_row.modulate.a = 1.0
		tw.tween_property(_util_row, "modulate:a", 0.78, 0.35).set_delay(0.15)
		CrooksTheme.press_keycap(_util_caps[key_name]["cap"], CrooksTheme.BRASS_GOLD)

func flash_keycap(action_id: String) -> void:
	if _active_keycaps.has(action_id):
		var entry: Dictionary = _active_keycaps[action_id]
		CrooksTheme.press_keycap(entry["cap"], entry["accent"])
	elif _social_caps.has(action_id):
		var entry: Dictionary = _social_caps[action_id]
		CrooksTheme.press_keycap(entry["cap"], entry["accent"])

func pulse_dial(dir: int) -> void:
	CrooksTheme.pop_control(_focus_main_lbl, 1.14, 0.12)
	if dir < 0 and _chev_left.visible:
		CrooksTheme.pop_control(_chev_left, 1.30, 0.12)
	elif dir > 0 and _chev_right.visible:
		CrooksTheme.pop_control(_chev_right, 1.30, 0.12)

func _set_dial_glow(col: Color) -> void:
	if _dial_glow == null:
		return
	if not is_inside_tree():
		_dial_glow.modulate = col
		return
	if _dial_glow_tw != null and _dial_glow_tw.is_valid():
		_dial_glow_tw.kill()
	_dial_glow_tw = _dial_glow.create_tween()
	_dial_glow_tw.tween_property(_dial_glow, "modulate", col, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _price_tier_color(price: int, force_danger := false, force_bargain := false) -> Color:
	if force_danger:
		return CrooksTheme.BLOOD_DANGER
	if force_bargain or price <= 300:
		return CrooksTheme.FELT_SAFE
	if price >= 700:
		return CrooksTheme.BLOOD_DANGER
	return CrooksTheme.BRASS_HOT

func _set_chevron_breathe(active: bool, col: Color = CrooksTheme.BRASS_GOLD) -> void:
	_chev_left.accent_color = col
	_chev_right.accent_color = col
	_dia_left.accent_color = col
	_dia_right.accent_color = col
	if active and is_inside_tree():
		if _chev_breathe_tw == null or not _chev_breathe_tw.is_valid():
			_chev_breathe_tw = create_tween().set_loops()
			_chev_breathe_tw.tween_property(_chev_left, "nudge_x", -2.2, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_chev_breathe_tw.parallel().tween_property(_chev_right, "nudge_x", 2.2, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_chev_breathe_tw.tween_property(_chev_left, "nudge_x", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_chev_breathe_tw.parallel().tween_property(_chev_right, "nudge_x", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		if _chev_breathe_tw != null and _chev_breathe_tw.is_valid():
			_chev_breathe_tw.kill()
		_chev_left.nudge_x = 0.0
		_chev_right.nudge_x = 0.0

func _sync_phase_tag(core: GameCore) -> void:
	var txt := ""
	var col := CrooksTheme.ASH_MUTED
	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			if core.merchant_id == _local_pid:
				txt = L10n.pick("坐庄定价", "Your Deal")
				col = CrooksTheme.BRASS_HOT
			else:
				txt = L10n.pick("掌柜定价", "Dealer Turn")
				col = CrooksTheme.BRASS_DIM
		"BUYER_DECISION":
			if core.current_buyer_id == _local_pid:
				txt = L10n.pick("买家抉择", "Your Call")
				col = CrooksTheme.BRASS_GOLD
			else:
				txt = L10n.pick("对手验价", "Buyer Turn")
				col = CrooksTheme.BRASS_DIM
		"BOX_REVEAL":
			txt = L10n.pick("开盒揭晓", "Box Reveal")
			col = CrooksTheme.BRASS_HOT
		"SNIPE_TARGET":
			txt = L10n.pick("借刀锁定", "Hired Gun")
			col = CrooksTheme.BLOOD_DANGER
		"ROULETTE":
			txt = L10n.pick("轮盘时刻", "Roulette")
			col = CrooksTheme.BLOOD_DANGER
		"RENT_COLLECTION":
			txt = L10n.pick("房东收租", "Rent Night")
			col = CrooksTheme.BRASS_GOLD
		_:
			txt = ""

	_phase_pill.visible = not txt.is_empty()
	if not txt.is_empty():
		_phase_tag_lbl.text = txt
		_phase_tag_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if col == CrooksTheme.BLOOD_DANGER else col)
		_phase_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(col))

func _sync_rent_header(core: GameCore, human: Dictionary) -> void:
	_rent_amount_lbl.text = CrooksTheme.format_dollars(core.rent_amount)
	var chips := int(human.get("chips", 0))
	var is_short: bool = bool(human.get("alive", false)) and chips < core.rent_amount
	_rent_warn_pill.visible = is_short
	if is_short:
		var shortfall := core.rent_amount - chips
		_rent_warn_lbl.text = L10n.pick("缺 %s", "-%s", [CrooksTheme.format_dollars(shortfall)])
	_rent_amount_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER if is_short else CrooksTheme.BRASS_GOLD)
	_update_rent_pulse(is_short)

func _sync_turn_objective_banner(core: GameCore, human: Dictionary, draft_use_swap: bool, roulette_stage: int) -> void:
	if _turn_banner_wrap == null or _turn_banner == null or core == null:
		return
	var alive := bool(human.get("alive", false))
	var txt := ""
	var is_my_turn := false
	var accent := CrooksTheme.BRASS_DIM
	var text_col := CrooksTheme.PARCHMENT

	match core.phase:
		"MERCHANT_PEEK_AND_PRICE":
			if alive and core.merchant_id == _local_pid:
				is_my_turn = true
				if draft_use_swap:
					accent = CrooksTheme.BLOOD_DANGER
					text_col = Color(1.0, 0.88, 0.84)
					txt = L10n.pick("轮到你坐庄 · 已暗换炸弹，[E] 拍桌推给下家", "Your Deal · Bomb armed! Press [E] to slide")
				else:
					accent = CrooksTheme.BRASS_HOT
					text_col = CrooksTheme.BRASS_HOT
					txt = L10n.pick("轮到你坐庄 · 调价并 [E] 拍桌推给下家", "Your Deal · Set price & press [E] to slide")
			else:
				var mname := L10n.player_name(core.get_player(core.merchant_id))
				if mname.is_empty():
					mname = L10n.pick("掌柜", "Dealer")
				accent = CrooksTheme.BRASS_DIM
				text_col = CrooksTheme.PARCHMENT
				txt = L10n.pick("等待 %s 坐庄报价…", "Waiting for %s to set price…", [mname])
		"BUYER_DECISION":
			if alive and core.current_buyer_id == _local_pid:
				is_my_turn = true
				accent = CrooksTheme.BRASS_HOT
				text_col = CrooksTheme.BRASS_HOT
				if core.can_afford(_local_pid):
					txt = L10n.pick("轮到你抉择 · [E] 花 %s 买盒 或 [Q] 过牌降 $%d", "Your Call · [E] Buy for %s or [Q] Pass (-$%d)", [CrooksTheme.format_dollars(core.asking_price), GameCore.PASS_DISCOUNT])
				else:
					txt = L10n.pick("轮到你抉择 · 筹码不足，按 [Q] 过牌降 $%d", "Your Call · Not enough chips, press [Q] to Pass (-$%d)", [GameCore.PASS_DISCOUNT])
			else:
				var bname := L10n.player_name(core.get_player(core.current_buyer_id))
				if bname.is_empty():
					bname = L10n.pick("下家", "Buyer")
				accent = CrooksTheme.BRASS_DIM
				text_col = CrooksTheme.PARCHMENT
				txt = L10n.pick("等待 %s 决定买盒或过牌…", "Waiting for %s to buy or pass…", [bname])
		"SNIPE_TARGET":
			if alive and core.snipe_shooter_id == _local_pid:
				is_my_turn = true
				accent = CrooksTheme.BLOOD_DANGER
				text_col = Color(1.0, 0.88, 0.84)
				txt = L10n.pick("借刀杀人！A/D 选目标 · [E] 逼其扣扳机", "Hired Gun! A/D pick target · [E] Force trigger")
			else:
				var sname := L10n.player_name(core.get_player(core.snipe_shooter_id))
				if sname.is_empty():
					sname = L10n.pick("对手", "Opponent")
				accent = CrooksTheme.BLOOD_DANGER
				text_col = Color(1.0, 0.82, 0.78)
				txt = L10n.pick("%s 正在瞄准目标…", "%s is picking a target…", [sname])
		"ROULETTE":
			if alive and core.roulette_target_id == _local_pid:
				is_my_turn = true
				accent = CrooksTheme.BLOOD_DANGER
				text_col = Color(1.0, 0.88, 0.84)
				txt = L10n.pick("轮到你扣扳机！按 [SPACE] 开枪", "Your trigger! Press [SPACE] to fire") if roulette_stage == 0 else L10n.pick("轮到你扣扳机 · 屏住呼吸…", "Your trigger · Hold your breath…")
			else:
				var rname := L10n.player_name(core.get_player(core.roulette_target_id))
				if rname.is_empty():
					rname = L10n.pick("对手", "Opponent")
				accent = CrooksTheme.BLOOD_DANGER
				text_col = Color(1.0, 0.82, 0.78)
				txt = L10n.pick("%s 正在扣扳机…", "%s is pulling the trigger…", [rname])
		_:
			txt = ""

	if txt.is_empty():
		_turn_banner_wrap.visible = false
		_turn_banner_was_mine = false
		_turn_banner_last_phase = core.phase
		return

	_turn_banner_wrap.visible = true
	_turn_banner.add_theme_stylebox_override("panel", _make_turn_banner_style(accent, is_my_turn))
	_turn_banner_lbl.text = txt
	_turn_banner_lbl.add_theme_font_size_override("font_size", 15 if is_my_turn else 14)
	_turn_banner_lbl.add_theme_color_override("font_color", text_col)
	_turn_banner_marker.visible = is_my_turn
	_turn_banner_marker.accent_color = accent
	_turn_banner_dia_l.visible = not is_my_turn
	_turn_banner_dia_l.accent_color = accent
	_turn_banner_dia_r.visible = is_my_turn
	_turn_banner_dia_r.accent_color = accent

	var became_my_turn := is_my_turn and ((not _turn_banner_was_mine) or (core.phase != _turn_banner_last_phase))
	_turn_banner_was_mine = is_my_turn
	_turn_banner_last_phase = core.phase

	if became_my_turn and is_inside_tree():
		if _turn_banner_tw != null and _turn_banner_tw.is_valid():
			_turn_banner_tw.kill()
		_turn_banner.pivot_offset = _turn_banner.size * 0.5
		_turn_banner.scale = Vector2(0.94, 0.94)
		_turn_banner.modulate = Color(1.32, 1.20, 0.96, 1.0)
		_turn_banner_wrap.offset_top = 49.0
		_turn_banner_wrap.offset_bottom = 85.0
		_turn_banner_tw = create_tween().set_parallel(true)
		_turn_banner_tw.tween_property(_turn_banner_wrap, "offset_top", 54.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_turn_banner_tw.tween_property(_turn_banner_wrap, "offset_bottom", 90.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_turn_banner_tw.tween_property(_turn_banner, "scale", Vector2(1.03, 1.03), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_turn_banner_tw.tween_property(_turn_banner, "scale", Vector2.ONE, 0.14).set_delay(0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_turn_banner_tw.tween_property(_turn_banner, "modulate", Color.WHITE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func sync_from_core(core: GameCore, draft_price: int, draft_use_swap: bool, snipe_target_name: String, roulette_stage := 0, social_on_cooldown := false, emote_cooldowns: Dictionary = {}) -> void:
	_last_core = core
	_last_sync_args = {
		"draft_price": draft_price,
		"draft_use_swap": draft_use_swap,
		"snipe_target_name": snipe_target_name,
		"roulette_stage": roulette_stage,
		"social_on_cooldown": social_on_cooldown,
		"emote_cooldowns": emote_cooldowns.duplicate(),
	}
	var human := core.get_player(_local_pid)
	if human.is_empty():
		return

	# Top-left Art-Deco Night Header, Phase Pill & Live Rent Shortfall
	_night_lbl.text = L10n.pick("第 %s 夜  ·  %d/%d 轮", "NIGHT %s  ·  %d/%d", [CrooksTheme.to_roman(core.night), core.round_in_night, core.rounds_per_night])
	_sync_phase_tag(core)
	_sync_rent_header(core, human)
	update_opponent_strip(core)
	_sync_turn_objective_banner(core, human, draft_use_swap, roulette_stage)

	# Bottom-left Chips
	_update_chips_counter(int(human["chips"]))
	if not bool(human["alive"]):
		_role_lbl.text = L10n.pick("已出局 · 旁观", "OUT · Spectating")
		_role_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	elif core.merchant_id == _local_pid:
		_role_lbl.text = L10n.pick("本轮掌柜", "Dealer")
		_role_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	else:
		_role_lbl.text = ""

	# Bottom-left Revolver Cylinder + Live Odds Badge
	_cylinder.total_chambers = int(human["total_chambers"])
	_cylinder.shots_fired = int(human["shots_fired"])
	var rem := maxi(1, int(human["total_chambers"]) - int(human["shots_fired"]))
	var in_self_roulette := (core.phase == "ROULETTE" and core.roulette_target_id == _local_pid)
	var danger := rem <= 2 or in_self_roulette
	_cylinder.set_danger_pulse(danger)
	_odds_lbl.text = GameCore.get_odds_text(human)
	_odds_lbl.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if danger else CrooksTheme.BRASS_HOT)
	_odds_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BLOOD_DANGER if danger else CrooksTheme.BRASS_GOLD))

	# Bottom-left Fanned Tarot Cards + crisp 1-line punchy badge
	var cards: Array = human["cheat_cards"]
	var already_peeked: bool = core.box.get("known_by", []).has(_local_pid)
	var is_human_merch := bool(human["alive"]) and core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == _local_pid
	var is_human_buyer := bool(human["alive"]) and core.phase == "BUYER_DECISION" and core.current_buyer_id == _local_pid
	var can_use_peek := is_human_buyer and cards.has("PEEK") and not already_peeked
	var can_use_swap := (is_human_merch or is_human_buyer) and cards.has("SWAP")
	var dual_cheat := can_use_peek and can_use_swap

	_sync_tarot_cards(cards if bool(human["alive"]) else [], can_use_peek, can_use_swap, draft_use_swap, is_human_merch, dual_cheat, bool(human["alive"]))
	_rebuild_decision_and_keycaps(core, human, draft_price, draft_use_swap, snipe_target_name, already_peeked, can_use_peek, can_use_swap, dual_cheat, roulette_stage)
	_sync_social_keycaps(core, human, social_on_cooldown, emote_cooldowns)
	if _tab_ledger.visible:
		_rebuild_tab_ledger()

## Lightweight surgical update for Drink/Smoke/Emote deductions & cooldown transitions
func sync_human_chips_only(core: GameCore, social_on_cooldown := false, emote_cooldowns: Dictionary = {}) -> void:
	_last_core = core
	var human := core.get_player(_local_pid)
	if human.is_empty():
		return
	_sync_rent_header(core, human)
	update_opponent_strip(core)
	_update_chips_counter(int(human["chips"]))
	_sync_social_keycaps(core, human, social_on_cooldown, emote_cooldowns)
	if _tab_ledger.visible:
		_rebuild_tab_ledger()

func _sync_social_keycaps(core: GameCore, human: Dictionary, on_cooldown: bool, emote_cooldowns: Dictionary = {}) -> void:
	var alive := bool(human.get("alive", false))
	var active_phase := core.phase != "TITLE" and core.phase != "ROULETTE" and core.phase != "GAME_OVER" and core.phase != "RENT_COLLECTION"
	var show_social := alive and active_phase
	_social_row.visible = show_social
	if _emote_row != null:
		_emote_row.visible = show_social
	if _social_divider_row != null:
		_social_divider_row.visible = show_social and (not _active_keycaps.is_empty())
	_social_sep.visible = show_social and (not _active_keycaps.is_empty())
	if not show_social:
		_social_cd_wrap.visible = false
		return

	var chips := int(human.get("chips", 0))
	var can_drink := (not on_cooldown) and (float(emote_cooldowns.get("DRINK", 0.0)) <= 0.0) and chips >= GameCore.DRINK_COST
	var can_smoke := (not on_cooldown) and (float(emote_cooldowns.get("SMOKE", 0.0)) <= 0.0) and chips >= GameCore.SMOKE_COST
	var can_slam := (float(emote_cooldowns.get("SLAM_POINT", 0.0)) <= 0.0)
	var can_laugh := (float(emote_cooldowns.get("LAUGH", 0.0)) <= 0.0)
	var can_coin := (float(emote_cooldowns.get("COIN_FLIP", 0.0)) <= 0.0)
	_apply_social_cap_state("DRINK", can_drink)
	_apply_social_cap_state("SMOKE", can_smoke)
	_apply_social_cap_state("SLAM_POINT", can_slam)
	_apply_social_cap_state("LAUGH", can_laugh)
	_apply_social_cap_state("COIN_FLIP", can_coin)
	if not on_cooldown:
		_social_cd_wrap.visible = false

func _apply_social_cap_state(action_id: String, available: bool) -> void:
	if not _social_caps.has(action_id):
		return
	var entry: Dictionary = _social_caps[action_id]
	var row: Control = entry["row"]
	var act_lbl: Label = entry["action_lbl"]
	# Keep [1]-[5] social emotes noticeably quieter than primary turn action pills
	var target_a := 0.66 if available else 0.26
	act_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED if not available else Color(CrooksTheme.PARCHMENT.r, CrooksTheme.PARCHMENT.g, CrooksTheme.PARCHMENT.b, 0.86))
	if not is_inside_tree():
		row.modulate.a = target_a
		return
	if row.has_meta("_social_dim_tw"):
		var prev: Tween = row.get_meta("_social_dim_tw")
		if prev != null and prev.is_valid():
			prev.kill()
	var tw := row.create_tween()
	row.set_meta("_social_dim_tw", tw)
	var delay := 0.12 if not available else 0.0
	tw.tween_property(row, "modulate:a", target_a, 0.18).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _update_rent_pulse(active: bool) -> void:
	if active:
		if _rent_pulse_tw == null or not _rent_pulse_tw.is_valid():
			_rent_pulse_tw = create_tween().set_loops()
			_rent_pulse_tw.tween_property(_rent_amount_lbl, "modulate:a", 0.56, 0.68).set_trans(Tween.TRANS_SINE)
			_rent_pulse_tw.parallel().tween_property(_rent_warn_pill, "modulate:a", 0.62, 0.68).set_trans(Tween.TRANS_SINE)
			_rent_pulse_tw.tween_property(_rent_amount_lbl, "modulate:a", 1.0, 0.68).set_trans(Tween.TRANS_SINE)
			_rent_pulse_tw.parallel().tween_property(_rent_warn_pill, "modulate:a", 1.0, 0.68).set_trans(Tween.TRANS_SINE)
	else:
		if _rent_pulse_tw != null and _rent_pulse_tw.is_valid():
			_rent_pulse_tw.kill()
		_rent_amount_lbl.modulate.a = 1.0
		_rent_warn_pill.modulate.a = 1.0

func _update_chips_counter(new_val: int) -> void:
	if _displayed_chips < 0:
		_displayed_chips = new_val
		_target_chips = new_val
		_chips_lbl.text = CrooksTheme.format_dollars(new_val)
		return
	if new_val == _target_chips:
		return

	var delta := new_val - _target_chips
	var start_val := _displayed_chips
	_target_chips = new_val

	if _chips_tween != null and _chips_tween.is_valid():
		_chips_tween.kill()
	_chips_tween = create_tween()
	_chips_tween.tween_method(
		func(v: float) -> void:
			_displayed_chips = int(round(v))
			_chips_lbl.text = CrooksTheme.format_dollars(_displayed_chips),
		float(start_val),
		float(new_val),
		0.35
	).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

	if delta != 0 and is_inside_tree():
		_spawn_chip_delta(delta)
		_flash_chips_label(delta < 0)

func _flash_chips_label(is_deduction: bool) -> void:
	if _chips_lbl == null or not _chips_lbl.is_inside_tree():
		return
	CrooksTheme.pop_control(_chips_lbl, 1.09, 0.16)
	if _chips_lbl.has_meta("_chip_flash_tw"):
		var prev: Tween = _chips_lbl.get_meta("_chip_flash_tw")
		if prev != null and prev.is_valid():
			prev.kill()
	var tw := _chips_lbl.create_tween()
	_chips_lbl.set_meta("_chip_flash_tw", tw)
	_chips_lbl.modulate = Color(1.20, 0.72, 0.68, 1.0) if is_deduction else Color(0.76, 1.22, 0.88, 1.0)
	tw.tween_property(_chips_lbl, "modulate", Color.WHITE, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Spawns chip delta in its own dedicated horizontal lane cleanly to the RIGHT of $1,000
## (never overlaps the cheat card badge above or the revolver cylinder on the left!).
func _spawn_chip_delta(delta: int) -> void:
	var positive := delta > 0
	var txt := ("+" if positive else "") + CrooksTheme.format_dollars(delta)
	var col := CrooksTheme.FELT_SAFE if positive else CrooksTheme.BLOOD_DANGER
	var popup := CrooksTheme.make_label(txt, 18, col, true, true)
	popup.position = Vector2(2.0, 5.0)
	popup.scale = Vector2(0.86, 0.86)
	_delta_anchor.add_child(popup)

	var tw := popup.create_tween().set_parallel(true)
	tw.tween_property(popup, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "position:x", 18.0, 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "position:y", -3.0, 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(popup, "modulate:a", 0.0, 0.45).set_delay(0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(popup.queue_free)

func _spawn_card_use_dissolve(ctype: String, global_rect: Rect2, rot_deg: float) -> void:
	if not is_inside_tree() or _fly_layer == null:
		return
	var is_peek := (ctype == "PEEK")
	var accent := CrooksTheme.BRASS_HOT if is_peek else CrooksTheme.BLOOD_DANGER
	var flash_tint := Color(1.65, 1.38, 0.78, 1.0) if is_peek else Color(1.80, 0.42, 0.34, 1.0)

	var ghost := PanelContainer.new()
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.size = global_rect.size if global_rect.size.x > 10.0 else Vector2(60, 84)
	ghost.pivot_offset = ghost.size * 0.5
	ghost.position = global_rect.position - _fly_layer.global_position
	ghost.rotation_degrees = rot_deg

	var sb := StyleBoxFlat.new()
	sb.bg_color = CrooksTheme.WOOD_DARK
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.92)
	sb.shadow_size = 16
	sb.set_content_margin_all(2)
	ghost.add_theme_stylebox_override("panel", sb)

	var art := TextureRect.new()
	art.texture = CrooksTheme.load_tex(CrooksTheme.TEX_CARD_PEEK if is_peek else CrooksTheme.TEX_CARD_SWAP)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.add_child(art)
	_fly_layer.add_child(ghost)

	# Sleek 0.24s play dissolve / upward flick-out tween before freeing
	var flick_dx := -6.0 if is_peek else 16.0
	var flick_dy := -48.0 if is_peek else -54.0
	var flick_rot := rot_deg + (-10.0 if is_peek else 18.0)
	var target_scale := Vector2(1.16, 1.16) if is_peek else Vector2(1.22, 1.22)
	ghost.modulate = flash_tint
	var tw := ghost.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "position", ghost.position + Vector2(flick_dx, flick_dy), 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "rotation_degrees", flick_rot, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "scale", target_scale, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ghost.queue_free)

func _sync_tarot_cards(cards: Array, can_peek: bool, can_swap: bool, swap_armed: bool, is_merchant: bool, dual_cheat: bool, allow_dissolve: bool = true) -> void:
	var sig := "%s|%s|%s|%s|%s|%s" % [",".join(PackedStringArray(cards)), str(can_peek), str(can_swap), str(swap_armed), str(is_merchant), str(dual_cheat)]
	if sig == _last_card_sig:
		return
	_last_card_sig = sig

	var next_cards: Array[String] = []
	for c_raw in cards:
		next_cards.append(str(c_raw))

	# Detect consumed cheat card(s) and launch 0.24s play dissolve / upward flick-out before freeing
	if allow_dissolve and not _is_spectating and is_inside_tree() and next_cards.size() < _last_cards.size():
		var remaining: Array[String] = next_cards.duplicate()
		for ch in _cards_row.get_children():
			if ch is Control and ch.has_meta("_card_type"):
				var old_type: String = str(ch.get_meta("_card_type"))
				var found_idx := remaining.find(old_type)
				if found_idx >= 0:
					remaining.remove_at(found_idx)
				else:
					var panel_ref: Control = ch.get_meta("_card_panel") as Control if ch.has_meta("_card_panel") else (ch as Control)
					if panel_ref != null and is_instance_valid(panel_ref):
						_spawn_card_use_dissolve(old_type, panel_ref.get_global_rect(), panel_ref.rotation_degrees)
	_last_cards = next_cards

	for ch in _cards_row.get_children():
		ch.queue_free()

	if cards.is_empty():
		_card_guide_col.visible = false
		return

	var peek_tagged := false
	var swap_tagged := false
	for i in range(cards.size()):
		var ctype: String = str(cards[i])
		var is_peek := (ctype == "PEEK")
		var key_label := ""
		var usable := false
		if is_peek and can_peek and not peek_tagged:
			usable = true
			peek_tagged = true
			key_label = "F"
		elif (not is_peek) and can_swap and not swap_tagged:
			usable = true
			swap_tagged = true
			key_label = "G" if dual_cheat else "F"

		var slot := Control.new()
		slot.custom_minimum_size = Vector2(62, 92)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.set_meta("_card_type", ctype)

		var card_panel := PanelContainer.new()
		card_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_panel.position = Vector2(0, 10 if not usable else 5)
		card_panel.size = Vector2(60, 84)
		card_panel.pivot_offset = Vector2(30, 42)
		card_panel.rotation_degrees = -4.5 if (i % 2 == 0) else 4.0
		slot.set_meta("_card_panel", card_panel)

		var border_col := CrooksTheme.BLOOD_DANGER if (not is_peek and swap_armed) else (CrooksTheme.BRASS_HOT if usable else CrooksTheme.BRASS_DIM)
		var sb := StyleBoxFlat.new()
		sb.bg_color = CrooksTheme.WOOD_DARK
		sb.border_color = border_col
		sb.set_border_width_all(2 if usable else 1)
		sb.set_corner_radius_all(3)
		if usable:
			sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.78)
			sb.shadow_size = 9
		else:
			sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.65)
			sb.shadow_size = 4
		sb.set_content_margin_all(2)
		card_panel.add_theme_stylebox_override("panel", sb)

		var art := TextureRect.new()
		art.texture = CrooksTheme.load_tex(CrooksTheme.TEX_CARD_PEEK if is_peek else CrooksTheme.TEX_CARD_SWAP)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.modulate = Color.WHITE if usable else Color(0.68, 0.63, 0.56, 0.88)
		card_panel.add_child(art)
		slot.add_child(card_panel)

		if usable and not key_label.is_empty():
			var tag := PanelContainer.new()
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag.position = Vector2(36, 0)
			tag.custom_minimum_size = Vector2(24, 22)
			tag.add_theme_stylebox_override("panel", CrooksTheme.make_keycap_style(border_col, true))
			var tl := CrooksTheme.make_label(key_label, 11, CrooksTheme.BRASS_HOT, true, true)
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tag.add_child(tl)
			slot.add_child(tag)

		_cards_row.add_child(slot)
		if usable and is_inside_tree():
			var tw := card_panel.create_tween()
			tw.tween_property(card_panel, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Crisp 1-line punchy badge beside fanned cards (zero verbose gray helper clutter!)
	_card_guide_col.visible = true
	if dual_cheat:
		_set_card_badge(L10n.pick("[F] 偷窥  ·  [G] 掉包", "[F] Peek  ·  [G] Swap"), CrooksTheme.BRASS_HOT, true)
	elif can_peek:
		_set_card_badge(L10n.pick("[F] 偷窥镜 · 私密验盒", "[F] Peek Glass · Secret Look"), CrooksTheme.BRASS_HOT, true)
	elif can_swap and is_merchant and swap_armed:
		_set_card_badge(L10n.pick("[F] 掉包计 · 已武装", "[F] Sleight Swap · Armed"), CrooksTheme.BLOOD_DANGER, true)
	elif can_swap:
		_set_card_badge(L10n.pick("[F] 掉包计 · 暗换炸弹", "[F] Sleight Swap · Plant Bomb"), CrooksTheme.BLOOD_DANGER, true)
	else:
		var first_card := str(cards[0])
		_set_card_badge(L10n.pick("偷窥镜 · 待机", "Peek Glass · Idle") if first_card == "PEEK" else L10n.pick("掉包计 · 待机", "Sleight Swap · Idle"), CrooksTheme.ASH_MUTED, false)

func _set_card_badge(title: String, accent: Color, active: bool) -> void:
	_card_guide_col.modulate.a = 1.0 if active else 0.72
	_card_guide_title.text = title
	_card_guide_title.add_theme_color_override("font_color", CrooksTheme.PARCHMENT if (active and accent == CrooksTheme.BLOOD_DANGER) else accent)
	_card_guide_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(accent if active else CrooksTheme.BRASS_DIM))

func _find_richest_player(core: GameCore) -> Dictionary:
	var best: Dictionary = {}
	for p in core.get_alive_players():
		if best.is_empty() or int(p["chips"]) > int(best["chips"]):
			best = p
	return best

func _make_peek_strip_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var dark_obs := Color(0.055, 0.039, 0.031, 0.94)
	sb.bg_color = dark_obs.lerp(Color(accent.r, accent.g, accent.b, 0.94), 0.10)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	sb.border_width_left = 4
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb

func _update_peek_cue(core: GameCore, as_merchant: bool, draft_use_swap: bool, can_use_swap: bool = false) -> void:
	var actual_item: String = str(core.box.get("actual_item", "HIDDEN"))
	var gold_val := int(core.box.get("gold_value", 800))
	var eff_item := "BOMB" if (as_merchant and draft_use_swap) else actual_item
	if eff_item == "HIDDEN" or eff_item.is_empty():
		_peek_panel.visible = false
		_peek_row.visible = false
		_peek_was_visible = false
		return

	var gold_str := CrooksTheme.format_dollars(gold_val)
	var accent := CrooksTheme.BRASS_GOLD
	var text_col := CrooksTheme.PARCHMENT
	var line := ""

	if as_merchant and draft_use_swap:
		accent = CrooksTheme.BLOOD_DANGER
		text_col = Color(1.0, 0.86, 0.82)
		line = L10n.pick("已暗换：炸弹 · 定低价诱人买下！别被退回", "SWAPPED: BOMB · Price low to bait a buyer! Don't let it bounce back")
	elif eff_item == "GOLD":
		accent = CrooksTheme.BRASS_HOT
		text_col = CrooksTheme.BRASS_HOT
		if as_merchant:
			line = L10n.pick("盒内：纯金 %s · 报价越接近 %s 赚越多", "INSIDE: GOLD %s · Closer to %s = bigger profit", [gold_str, gold_str])
		else:
			line = L10n.pick("偷窥：纯金 %s · 只要价格低于 %s 买下就赚！", "PEEKED: GOLD %s · Any price under %s is pure profit!", [gold_str, gold_str])
	elif eff_item == "BOMB":
		accent = CrooksTheme.BLOOD_DANGER
		text_col = Color(1.0, 0.86, 0.82)
		if as_merchant:
			line = L10n.pick("盒内：炸弹 · 定低价诱人买下！别被退回", "INSIDE: BOMB · Price low to bait a buyer! Don't let it bounce back")
		elif core.buyer_queue.size() <= 1:
			line = L10n.pick("偷窥：炸弹！快按 [Q] 过牌退回掌柜！", "PEEKED: BOMB! Press [Q] to bounce it back to the dealer!")
		else:
			line = L10n.pick("偷窥：炸弹！快按 [Q] 过牌甩给别人！", "PEEKED: BOMB! Press [Q] to dump it on the next player!")
	elif eff_item == "SNIPE":
		accent = CrooksTheme.BLOOD_DANGER
		text_col = Color(1.0, 0.88, 0.82)
		if as_merchant:
			line = L10n.pick("盒内：借刀杀人 · 抬高报价防买走，或 [F] 暗换炸弹", "INSIDE: HIRED GUN · Price high to deter buyers, or [F] Swap to Bomb") if can_use_swap else L10n.pick("盒内：借刀杀人 · 抬高报价防买走，谨防反杀", "INSIDE: HIRED GUN · Price high so nobody shoots you!")
		else:
			line = L10n.pick("偷窥：借刀杀人 · 买下可指定一人扣扳机！", "PEEKED: HIRED GUN · Buy to force any rival to pull the trigger!")
	else:
		accent = CrooksTheme.FELT_SAFE
		text_col = Color(0.76, 0.98, 0.86)
		var rich := _find_richest_player(core)
		var rname := L10n.player_name(rich)
		if rname.is_empty():
			rname = L10n.pick("首富", "Richest")
		if as_merchant:
			line = L10n.pick("盒内：劫富济贫 · 买下会与首富（%s）互换筹码", "INSIDE: ROBIN HOOD · Buyer swaps all chips with richest (%s)", [rname])
		else:
			line = L10n.pick("偷窥：劫富济贫 · 买下与首富（%s）互换筹码！", "PEEKED: ROBIN HOOD · Buy to swap all chips with %s!", [rname])

	var just_revealed := not _peek_was_visible
	_peek_was_visible = true
	_peek_panel.add_theme_stylebox_override("panel", _make_peek_strip_style(accent))
	_peek_panel.visible = true
	_peek_row.visible = true
	_peek_glyph.glyph_id = eff_item
	_peek_glyph.accent_color = accent
	_peek_lbl.text = line
	_peek_lbl.add_theme_color_override("font_color", text_col)
	if just_revealed and is_inside_tree():
		CrooksTheme.pop_control(_peek_panel, 1.04, 0.16)

func _make_primary_action_pill_style(accent: Color, primary: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if primary:
		sb.bg_color = Color(
			lerpf(0.068, accent.r, 0.24),
			lerpf(0.048, accent.g, 0.20),
			lerpf(0.036, accent.b, 0.16),
			0.95
		)
		sb.border_color = Color(
			lerpf(accent.r, CrooksTheme.BRASS_HOT.r, 0.28),
			lerpf(accent.g, CrooksTheme.BRASS_HOT.g, 0.28),
			lerpf(accent.b, CrooksTheme.BRASS_HOT.b, 0.28),
			0.98
		)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 3
		sb.border_width_bottom = 3
		sb.shadow_color = Color(accent.r * 0.50, accent.g * 0.34, accent.b * 0.16, 0.60)
		sb.shadow_size = 9
		sb.shadow_offset = Vector2(0, 2)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
	else:
		sb.bg_color = Color(0.072, 0.050, 0.038, 0.88)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.62)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 2
		sb.border_width_bottom = 1
		sb.shadow_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.62)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 9.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
	sb.set_corner_radius_all(6 if primary else 5)
	return sb

func _add_keycap(action_id: String, key_txt: String, action_txt: String, accent: Color = CrooksTheme.BRASS_GOLD, primary := false, clickable := true) -> void:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override("panel", _make_primary_action_pill_style(accent, primary))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 12 if primary else 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)

	var act_col := Color(1.0, 0.92, 0.88) if (primary and accent == CrooksTheme.BLOOD_DANGER) else (CrooksTheme.BRASS_HOT if primary else CrooksTheme.PARCHMENT)
	var act_lbl := CrooksTheme.make_label(action_txt, 17 if primary else 15, act_col, false, true)
	act_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(act_lbl)

	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_stylebox_override("panel", CrooksTheme.make_keycap_style(accent, primary))
	var cap_w := 74.0 if key_txt == "SPACE" else (54.0 if primary else 46.0)
	cap.custom_minimum_size = Vector2(cap_w, 36.0 if primary else 30.0)
	cap.set_meta("_cap_highlight", primary)
	var key_lbl := CrooksTheme.make_label(key_txt, 15 if primary else 13, CrooksTheme.BRASS_HOT if primary else CrooksTheme.PARCHMENT, true, true)
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(key_lbl)
	row.add_child(cap)

	if clickable:
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pill.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					action_requested.emit(action_id)
		)
	else:
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_ctx_keycaps_box.add_child(pill)
	_active_keycaps[action_id] = {
		"row": pill,
		"cap": cap,
		"key_lbl": key_lbl,
		"action_lbl": act_lbl,
		"accent": accent,
		"highlight": primary,
	}

	# Subtle breathing glow pulse on the main confirm action ([E] / [SPACE])
	if primary and is_inside_tree() and (_primary_pulse_tw == null or not _primary_pulse_tw.is_valid()):
		cap.pivot_offset = cap.custom_minimum_size * 0.5
		_primary_pulse_tw = create_tween().set_loops()
		_primary_pulse_tw.tween_property(pill, "modulate", Color(1.14, 1.09, 1.02, 1.0), 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_primary_pulse_tw.parallel().tween_property(cap, "scale", Vector2(1.04, 1.04), 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_primary_pulse_tw.tween_property(pill, "modulate", Color.WHITE, 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_primary_pulse_tw.parallel().tween_property(cap, "scale", Vector2.ONE, 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _rebuild_decision_and_keycaps(
	core: GameCore,
	human: Dictionary,
	draft_price: int,
	draft_use_swap: bool,
	snipe_target_name: String,
	already_peeked: bool,
	can_use_peek: bool,
	can_use_swap: bool,
	dual_cheat: bool,
	roulette_stage: int
) -> void:
	if _primary_pulse_tw != null and _primary_pulse_tw.is_valid():
		_primary_pulse_tw.kill()
	for ch in _ctx_keycaps_box.get_children():
		ch.queue_free()
	_active_keycaps.clear()
	_center_stack.visible = false
	_peek_panel.visible = false
	_peek_row.visible = false
	_whisper_lbl.visible = false
	_chev_left.visible = false
	_chev_right.visible = false
	_dia_left.visible = false
	_dia_right.visible = false
	_set_chevron_breathe(false)

	if core.phase == "MERCHANT_PEEK_AND_PRICE" and core.merchant_id == _local_pid:
		_center_stack.visible = true
		_update_peek_cue(core, true, draft_use_swap, can_use_swap)
		_focus_main_lbl.add_theme_font_override("font", CrooksTheme.display_num())
		_focus_main_lbl.add_theme_font_size_override("font_size", 42)
		_focus_main_lbl.text = CrooksTheme.format_dollars(draft_price)
		var dial_col := _price_tier_color(draft_price, draft_use_swap, false)
		_focus_main_lbl.add_theme_color_override("font_color", dial_col)
		_focus_rule.accent_color = dial_col
		_set_dial_glow(dial_col)
		_focus_sub_lbl.text = L10n.pick("A / D 调整报价  ·  E 拍桌推给下家", "A / D Adjust Price  ·  E Slam & Slide")
		_chev_left.visible = true
		_chev_right.visible = true
		_dia_left.visible = true
		_dia_right.visible = true
		_set_chevron_breathe(true, dial_col)

		_add_keycap("ADJUST", "A / D", L10n.pick("调整报价", "Adjust Price"), CrooksTheme.BRASS_GOLD, false, false)
		if can_use_swap:
			_add_keycap("CHEAT", "F", L10n.pick("取消掉包计", "Disarm Swap") if draft_use_swap else L10n.pick("掉包计 · 换炸弹", "Swap · Plant Bomb"), CrooksTheme.BLOOD_DANGER, false, true)
		_add_keycap("CONFIRM", "E", L10n.pick("拍桌开价", "Slam Price"), CrooksTheme.BLOOD_DANGER if draft_use_swap else CrooksTheme.BRASS_HOT, true, true)

	elif core.phase == "BUYER_DECISION" and core.current_buyer_id == _local_pid:
		_center_stack.visible = true
		if already_peeked:
			_update_peek_cue(core, false, false, can_use_swap)
		else:
			_peek_was_visible = false
		var merch_name: String = L10n.player_name(core.get_player(core.merchant_id))
		if merch_name.is_empty():
			merch_name = L10n.pick("掌柜", "Dealer")
		var affordable := core.can_afford(_local_pid)
		var known_gold_bargain := already_peeked and str(core.box.get("actual_item", "")) == "GOLD" and int(core.box.get("gold_value", 0)) > core.asking_price
		var known_bomb := already_peeked and str(core.box.get("actual_item", "")) == "BOMB"
		var dial_col := _price_tier_color(core.asking_price, (not affordable) or known_bomb, known_gold_bargain)

		_focus_main_lbl.add_theme_font_override("font", CrooksTheme.display_num())
		_focus_main_lbl.add_theme_font_size_override("font_size", 42)
		_focus_main_lbl.text = CrooksTheme.format_dollars(core.asking_price)
		_focus_main_lbl.add_theme_color_override("font_color", dial_col)
		_focus_rule.accent_color = dial_col
		_set_dial_glow(dial_col)
		_dia_left.visible = true
		_dia_right.visible = true
		_dia_left.accent_color = dial_col
		_dia_right.accent_color = dial_col
		_focus_sub_lbl.text = L10n.pick("%s 报价 · 筹码不足", "%s asks · Not enough chips", [merch_name]) if not affordable else (L10n.pick("%s 报价 · 已私密看穿", "%s asks · Peeked inside", [merch_name]) if already_peeked else L10n.pick("%s 报价 · 信还是不信？", "%s asks · Trust or bluff?", [merch_name]))

		if affordable:
			_add_keycap("BUY", "E", L10n.pick("买下开盒", "Buy & Open"), CrooksTheme.FELT_SAFE, not known_bomb, true)
		_add_keycap("PASS", "Q", L10n.pick("过牌降价 (-$%d)", "Pass (-$%d)", [GameCore.PASS_DISCOUNT]), CrooksTheme.BRASS_HOT if known_bomb else CrooksTheme.BRASS_GOLD, (not affordable) or known_bomb, true)
		if can_use_peek:
			_add_keycap("CHEAT", "F", L10n.pick("偷窥镜 · 偷看盒内", "Peek Glass · Look"), CrooksTheme.BRASS_HOT, false, true)
		if can_use_swap:
			_add_keycap("SWAP" if dual_cheat else "CHEAT", "G" if dual_cheat else "F", L10n.pick("掉包计 · 暗换炸弹", "Sleight Swap · Bomb"), CrooksTheme.BLOOD_DANGER, false, true)

	elif core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == _local_pid:
		_peek_was_visible = false
		_center_stack.visible = true
		_focus_main_lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
		_focus_main_lbl.add_theme_font_size_override("font_size", 34)
		_focus_main_lbl.text = snipe_target_name
		_focus_main_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
		_focus_rule.accent_color = CrooksTheme.BLOOD_DANGER
		_set_dial_glow(CrooksTheme.BLOOD_DANGER)
		_focus_sub_lbl.text = L10n.pick("借刀杀人 · 红光锁定目标", "Hired Gun · Lock your target")
		_chev_left.visible = true
		_chev_right.visible = true
		_dia_left.visible = true
		_dia_right.visible = true
		_set_chevron_breathe(true, CrooksTheme.BLOOD_DANGER)

		_add_keycap("ADJUST", "A / D", L10n.pick("切换目标", "Switch Target"), CrooksTheme.BRASS_GOLD, false, false)
		_add_keycap("CONFIRM", "E", L10n.pick("指定立刻开枪", "Force Trigger"), CrooksTheme.BLOOD_DANGER, true, true)

	elif core.phase == "ROULETTE" and core.roulette_target_id == _local_pid:
		_peek_was_visible = false
		_center_stack.visible = true
		_focus_main_lbl.add_theme_font_override("font", CrooksTheme.display_num())
		_focus_main_lbl.add_theme_font_size_override("font_size", 42)
		_focus_main_lbl.text = GameCore.get_odds_text(human)
		_focus_main_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
		_focus_rule.accent_color = CrooksTheme.BLOOD_DANGER
		_set_dial_glow(CrooksTheme.BLOOD_DANGER)
		_dia_left.visible = true
		_dia_right.visible = true
		_dia_left.accent_color = CrooksTheme.BLOOD_DANGER
		_dia_right.accent_color = CrooksTheme.BLOOD_DANGER
		match roulette_stage:
			1: _focus_sub_lbl.text = L10n.pick("拨转弹巢 · 拉起击锤…", "Spinning cylinder · Cocking hammer…")
			2: _focus_sub_lbl.text = L10n.pick("举枪抵住太阳穴…", "Barrel to the temple…")
			3: _focus_sub_lbl.text = L10n.pick("扣动扳机……", "Pulling the trigger……")
			_: _focus_sub_lbl.text = L10n.pick("命运轮盘 · 当前实弹概率", "Russian Roulette · Live Round Odds")
		if roulette_stage == 0:
			_add_keycap("PULL", "SPACE", L10n.pick("举枪扣扳机", "Pull Trigger"), CrooksTheme.BLOOD_DANGER, true, true)

	elif core.phase == "MERCHANT_PEEK_AND_PRICE" or core.phase == "BUYER_DECISION" or core.phase == "ROULETTE":
		_peek_was_visible = false
		_whisper_lbl.visible = true
		if not _handoff_text.is_empty():
			_whisper_lbl.text = _handoff_text
			_whisper_lbl.add_theme_color_override("font_color", _handoff_accent)
		elif core.phase == "MERCHANT_PEEK_AND_PRICE":
			_whisper_lbl.text = L10n.pick("%s 正在暗看黑箱并定价…", "%s is peeking and setting a price…", [L10n.player_name(core.get_player(core.merchant_id))])
			_whisper_lbl.add_theme_color_override("font_color", Color(CrooksTheme.PARCHMENT.r, CrooksTheme.PARCHMENT.g, CrooksTheme.PARCHMENT.b, 0.92))
		elif core.phase == "BUYER_DECISION":
			_whisper_lbl.text = L10n.pick("%s → %s 考虑中…", "%s → %s is deciding…", [CrooksTheme.format_dollars(core.asking_price), L10n.player_name(core.get_player(core.current_buyer_id))])
			_whisper_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
		else:
			_whisper_lbl.text = L10n.pick("%s 举起了左轮…", "%s raises the revolver…", [L10n.player_name(core.get_player(core.roulette_target_id))])
			_whisper_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	else:
		_peek_was_visible = false

	_center_velvet_scrim.visible = _center_stack.visible or _whisper_lbl.visible

func refresh_locale() -> void:
	if _rent_cap_lbl != null:
		_rent_cap_lbl.text = L10n.pick("本夜房租", "Rent Due")
	if _soc_tag_lbl != null:
		_soc_tag_lbl.text = L10n.pick("酒馆互动", "Emotes")
	var util_map := {"TAB": L10n.pick("战况", "Stats"), "F1": L10n.pick("图鉴", "Rules"), "ESC": L10n.pick("菜单", "Menu")}
	for k in util_map.keys():
		if _util_caps.has(k) and _util_caps[k].has("action_lbl"):
			(_util_caps[k]["action_lbl"] as Label).text = str(util_map[k])
	var soc_map := {
		"DRINK": L10n.pick("豪饮 -$%d", "Drink -$%d", [GameCore.DRINK_COST]),
		"SMOKE": L10n.pick("抽雪茄 -$%d", "Cigar -$%d", [GameCore.SMOKE_COST]),
		"SLAM_POINT": L10n.pick("拍桌", "Slam"),
		"LAUGH": L10n.pick("狂笑", "Laugh"),
		"COIN_FLIP": L10n.pick("抛筹码", "Flip"),
	}
	for k in soc_map.keys():
		if _social_caps.has(k) and _social_caps[k].has("action_lbl"):
			(_social_caps[k]["action_lbl"] as Label).text = str(soc_map[k])
	if _spectator_switch_lbl != null:
		_spectator_switch_lbl.text = L10n.pick("切换视角", "Switch View")
	if _spectator_skip_lbl != null:
		_spectator_skip_lbl.text = L10n.pick("跳过并结算", "Skip to End")
	if _spectator_net_lbl != null:
		_spectator_net_lbl.text = L10n.pick("联机观战中 · 自由环视牌桌", "Spectating Live · Look Around Freely")
	set_mic_status(_mic_mode, _mic_muted, _mic_speaking, _mic_rms)
	if _last_core != null and not _last_sync_args.is_empty():
		sync_from_core(
			_last_core,
			int(_last_sync_args.get("draft_price", 450)),
			bool(_last_sync_args.get("draft_use_swap", false)),
			str(_last_sync_args.get("snipe_target_name", "")),
			int(_last_sync_args.get("roulette_stage", 0)),
			bool(_last_sync_args.get("social_on_cooldown", false)),
			_last_sync_args.get("emote_cooldowns", {})
		)
