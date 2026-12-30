class_name RevolverCylinderControl
extends Control

## Custom 6-chamber machined brass & blued-steel revolver cylinder widget for Crook's Bar.
## Features specular metallic rim highlights, fluted edge notches, distinct live/spent
## chambers, smooth Tween spin animation, and high-risk crimson heartbeat halo.

@export var total_chambers := 6:
	set(v):
		var nv := maxi(1, v)
		if total_chambers != nv:
			total_chambers = nv
			_update_pulse_processing()
			queue_redraw()

@export var shots_fired := 0:
	set(v):
		var nv := clampi(v, 0, total_chambers)
		if shots_fired != nv:
			var increased := nv > shots_fired
			shots_fired = nv
			_update_pulse_processing()
			queue_redraw()
			if increased and is_inside_tree():
				pulse_spin()

var _spin_angle := 0.0
var _spin_tween: Tween = null
var _danger_pulse := false
var _pulse_phase := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(56, 56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func set_danger_pulse(active: bool) -> void:
	if _danger_pulse != active:
		_danger_pulse = active
		_update_pulse_processing()
		queue_redraw()

func _is_high_risk() -> bool:
	return (total_chambers - shots_fired) <= 2

func _update_pulse_processing() -> void:
	var need := _danger_pulse or _is_high_risk()
	set_process(need)
	if not need:
		_pulse_phase = 0.0

func _process(dt: float) -> void:
	_pulse_phase += dt * TAU * 1.2
	queue_redraw()

func pulse_spin() -> void:
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	var target_ang := _spin_angle + TAU / float(maxi(1, total_chambers))
	_spin_tween = create_tween()
	_spin_tween.tween_method(
		func(a: float) -> void:
			_spin_angle = a
			queue_redraw(),
		_spin_angle,
		target_ang,
		0.24
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	var center := size * 0.5
	var outer_r := minf(size.x, size.y) * 0.44
	var orbit_r := outer_r * 0.56
	var hole_r := outer_r * 0.215
	var high_risk := _is_high_risk()
	var pulsing := _danger_pulse or high_risk
	var pulse_val := 0.5 + 0.5 * sin(_pulse_phase) if pulsing else 0.0

	# Breathing crimson outer halo under high risk or active roulette
	if pulsing:
		var glow_r := outer_r + 1.8 + pulse_val * 2.2
		draw_arc(center, glow_r, 0.0, TAU, 48, Color(0.851, 0.239, 0.204, 0.18 + pulse_val * 0.38), 2.5, true)

	# Grounded dark drop shadow behind cylinder
	draw_circle(center + Vector2(0.0, 2.2), outer_r + 1.5, Color(0.02, 0.012, 0.008, 0.78))

	# Outer machined steel-brass drum body (two-tone bevel depth)
	draw_circle(center, outer_r, Color(0.145, 0.105, 0.072, 0.98))
	draw_circle(center + Vector2(0.4, 0.8), outer_r * 0.92, Color(0.095, 0.068, 0.048, 0.98))

	# Primary metallic rim + upper-left specular glint
	var rim_col := Color(0.878, 0.706, 0.353, 0.92)
	if high_risk:
		rim_col = Color(0.851, 0.239, 0.204, 0.84 + pulse_val * 0.16)
	elif _danger_pulse:
		rim_col = Color(0.878, 0.706, 0.353, 0.92).lerp(Color(0.851, 0.239, 0.204, 0.98), 0.35 + pulse_val * 0.45)
	draw_arc(center, outer_r - 0.9, 0.0, TAU, 48, rim_col, 2.1, true)
	draw_arc(center, outer_r - 1.1, PI * 0.98, PI * 1.62, 24, Color(0.988, 0.886, 0.608, 0.68), 1.4, true)
	draw_arc(center, outer_r - 3.6, 0.0, TAU, 40, Color(0.561, 0.420, 0.208, 0.42), 1.0, true)

	# Fluted notches on outer edge between chambers
	for i in range(total_chambers):
		var notch_ang := _spin_angle - PI * 0.5 + TAU * (float(i) + 0.5) / float(total_chambers)
		var notch_pos := center + Vector2(cos(notch_ang), sin(notch_ang)) * (outer_r - 2.0)
		draw_circle(notch_pos, outer_r * 0.070, Color(0.045, 0.028, 0.018, 0.95))
		draw_arc(notch_pos, outer_r * 0.072, notch_ang + PI * 0.6, notch_ang + PI * 1.4, 8, Color(0.988, 0.886, 0.608, 0.32), 0.9, true)

	# Center axle pin with metallic sheen
	draw_circle(center, outer_r * 0.18, Color(0.055, 0.035, 0.024, 0.95))
	draw_circle(center, outer_r * 0.15, Color(0.561, 0.420, 0.208, 0.96))
	draw_circle(center + Vector2(-0.6, -0.6), outer_r * 0.08, Color(0.988, 0.886, 0.608, 0.94))

	# 6 chambers around the drum
	for i in range(total_chambers):
		var ang := _spin_angle - PI * 0.5 + TAU * float(i) / float(total_chambers)
		var pos := center + Vector2(cos(ang), sin(ang)) * orbit_r
		var spent := i < shots_fired
		if spent:
			# Spent empty chamber (deep recessed bore with faint brass lip)
			draw_circle(pos, hole_r, Color(0.028, 0.018, 0.012, 0.98))
			draw_arc(pos, hole_r, 0.0, TAU, 20, Color(0.561, 0.420, 0.208, 0.46), 1.2, true)
			draw_arc(pos, hole_r * 0.72, PI * 0.15, PI * 0.85, 10, Color(0.878, 0.706, 0.353, 0.22), 0.9, true)
		else:
			# Remaining live-risk chamber (polished brass casing or crimson primer when <= 2 left)
			var casing := Color(0.851, 0.239, 0.204, 0.96) if high_risk else Color(0.878, 0.706, 0.353, 0.95)
			var primer := Color(0.988, 0.886, 0.608, 0.96) if not high_risk else Color(0.99, 0.78 + pulse_val * 0.14, 0.68, 0.98)
			draw_circle(pos, hole_r, casing)
			draw_arc(pos, hole_r, 0.0, TAU, 20, Color(0.055, 0.035, 0.024, 0.88), 1.2, true)
			draw_arc(pos, hole_r * 0.82, PI * 0.95, PI * 1.55, 10, Color(0.988, 0.886, 0.608, 0.65), 1.0, true)
			draw_circle(pos, hole_r * 0.42, primer)
			draw_circle(pos, hole_r * 0.16, Color(0.110, 0.075, 0.051, 0.78))
