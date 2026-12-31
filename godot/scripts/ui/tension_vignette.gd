class_name TensionVignette
extends ColorRect

## Crimson roulette heartbeat vignette + Liar's Bar-inspired gunshot death burst
## & drifting gun-smoke shader overlay (Layer 10, MOUSE_FILTER_IGNORE).
## - Pulses at 1.2 Hz during human ROULETTE turns
## - Flashes warm gold on blank relief or subtle danger on cheats
## - Unleashes radial jagged crimson/white-hot splatter + rising smoke on live hit (ref 19)

var _intensity := 0.0
var _base_tension := 0.0
var _spike := 0.0
var _flash_alpha := 0.0
var _flash_color := Color(1.0, 0.85, 0.55)
var _flash_rect := ColorRect.new()

var _impact_punch := 0.0
var _impact_decay := 1.0 / 0.35
var _impact_lethal := 1.0

var _death_burst := 0.0
var _death_decay := 0.55
var _smoke_alpha := 0.0
var _smoke_decay := 0.44
var _time_sec := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float impact_punch : hint_range(0.0, 1.0) = 0.0;
uniform float impact_lethal : hint_range(0.0, 1.0) = 1.0;
uniform float death_burst : hint_range(0.0, 1.0) = 0.0;
uniform float smoke_alpha : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv * vec2(0.86, 1.0));

	// 1. Classic 1.2 Hz roulette crimson heartbeat vignette
	float v = smoothstep(0.38, 1.22, d) * intensity;
	vec3 col = vec3(0.322, 0.043, 0.035);
	float alpha = v * 0.84;

	// 1B. Crisp 0.35s gunshot / bomb-reveal shock pulse + subtle radial chromatic/blood edge fringe
	if (impact_punch > 0.001) {
		float p = impact_punch;
		float ang_p = atan(uv.y, uv.x);
		float edge_r = smoothstep(0.50, 1.12, d + 0.036 * p);
		float edge_g = smoothstep(0.54, 1.14, d);
		float edge_b = smoothstep(0.58, 1.18, d - 0.032 * p);
		float wave_r = mix(0.60, 1.12, 1.0 - p);
		float shock_ring = exp(-pow((d - wave_r) * 7.5, 2.0)) * p * smoothstep(0.34, 0.62, d);
		float grain = 0.88 + 0.12 * sin(ang_p * 29.0 + time_sec * 18.0);
		vec3 lethal_col = vec3(
			0.92 * edge_r + 0.38 * shock_ring,
			0.14 * edge_g + 0.20 * shock_ring,
			0.18 * edge_b + 0.16 * shock_ring
		);
		vec3 bomb_col = vec3(
			0.98 * edge_r + 0.42 * shock_ring,
			0.38 * edge_g + 0.28 * shock_ring,
			0.14 * edge_b + 0.18 * shock_ring
		);
		vec3 punch_col = mix(bomb_col, lethal_col, impact_lethal) * grain;
		float punch_a = clamp((edge_r * 0.62 + shock_ring * 0.48) * p * mix(0.76, 0.94, impact_lethal), 0.0, 0.88);
		col = mix(col, punch_col, clamp(punch_a / max(alpha + punch_a, 0.001), 0.0, 1.0));
		alpha = clamp(alpha + punch_a * (1.0 - alpha * 0.45), 0.0, 0.94);
	}

	// 2. Gunshot radial jagged crimson + white-hot edge splatter (ref 19)
	if (death_burst > 0.001) {
		float ang = atan(uv.y, uv.x);
		float r1 = sin(ang * 17.0 + 1.1) * 0.5 + 0.5;
		float r2 = sin(ang * 39.0 - 2.4) * 0.5 + 0.5;
		float r3 = sin(ang * 83.0 + 0.7) * 0.5 + 0.5;
		float jagged = r1 * 0.44 + r2 * 0.34 + r3 * 0.22;

		float edge = mix(0.64, 0.96, 1.0 - death_burst * 0.82) - jagged * (0.30 * death_burst);
		float burst_mask = smoothstep(edge, edge + 0.20, d) * death_burst;

		// Inner crimson splatter streaks piercing inward
		float streak_pat = smoothstep(0.66, 0.94, r1 * 0.55 + r2 * 0.45) * smoothstep(0.46, 0.96, d);
		float blood_a = clamp(burst_mask * 0.94 + streak_pat * death_burst * 0.52, 0.0, 1.0);
		vec3 blood_col = mix(vec3(0.322, 0.043, 0.035), vec3(0.851, 0.239, 0.204), smoothstep(0.48, 0.96, d) * 0.78);

		// Scorched amber & white-hot outer fringe on initial impact
		float hot_ring = smoothstep(edge + 0.14, edge + 0.36, d) * death_burst * smoothstep(0.28, 0.82, r2 * 0.55 + r3 * 0.45);
		vec3 hot_col = mix(vec3(0.95, 0.62, 0.22), vec3(0.99, 0.94, 0.86), smoothstep(0.42, 0.88, hot_ring));

		vec3 impact_col = mix(blood_col, hot_col, clamp(hot_ring * 1.15, 0.0, 0.92));
		float impact_a = clamp(max(blood_a, hot_ring * 0.92), 0.0, 0.96);

		col = mix(col, impact_col, clamp(impact_a / max(alpha + impact_a, 0.001), 0.0, 1.0));
		alpha = clamp(alpha + impact_a * (1.0 - alpha * 0.45), 0.0, 0.96);
	}

	// 3. Soft drifting bluish-gray gun smoke across mid-upper viewport (ref 19)
	if (smoke_alpha > 0.001) {
		vec2 suv = UV * vec2(3.4, 2.6) + vec2(sin(UV.y * 4.2 + time_sec * 0.65) * 0.24, time_sec * 0.28);
		float n1 = sin(suv.x * 2.2 + sin(suv.y * 1.85)) * 0.5 + 0.5;
		float n2 = cos(suv.x * 3.5 - suv.y * 2.5 + time_sec * 0.42) * 0.5 + 0.5;
		float n3 = sin((suv.x + suv.y) * 2.9 - time_sec * 0.55) * 0.5 + 0.5;
		float wisp = pow(clamp(n1 * n2 * 0.85 + n3 * 0.22, 0.0, 1.0), 1.45);
		float smoke_region = smoothstep(1.02, 0.18, UV.y) * smoothstep(1.05, 0.12, abs(uv.x));
		float sm_a = wisp * smoke_region * smoke_alpha * 0.42;
		vec3 smoke_col = vec3(0.76, 0.80, 0.86);
		col = mix(col, smoke_col, clamp(sm_a / max(alpha + sm_a, 0.001), 0.0, 0.85));
		alpha = clamp(alpha + sm_a * (1.0 - alpha * 0.5), 0.0, 0.96);
	}

	COLOR = vec4(col, alpha);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	material = sm

	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 0.85, 0.55, 0.0)
	add_child(_flash_rect)
	_push_shader_params()

func set_tension(amount: float) -> void:
	_base_tension = clampf(amount, 0.0, 1.0)
	_push_shader_params()

func trigger_spike(amount := 0.45) -> void:
	_spike = maxf(_spike, amount)
	if _spike > 0.001:
		visible = true

func trigger_flash(col: Color, alpha := 0.45) -> void:
	_flash_color = col
	_flash_alpha = maxf(_flash_alpha, alpha)
	if _flash_alpha > 0.001:
		visible = true

## Crisp gunshot / bomb-reveal brief shock pulse (subtle chromatic/blood-edge flash decaying smoothly in 0.35s)
func trigger_impact_punch(is_lethal: bool = true) -> void:
	_impact_punch = 1.0
	_impact_lethal = 1.0 if is_lethal else 0.0
	_impact_decay = 1.0 / 0.35
	_spike = maxf(_spike, 0.56 if is_lethal else 0.34)
	if is_lethal:
		trigger_flash(Color(1.0, 0.30, 0.20), 0.38)
	else:
		trigger_flash(Color(1.0, 0.52, 0.18), 0.24)
	_push_shader_params()

## Visceral live-shot radial crimson splatter & rising gun-smoke impact (ref 19)
func trigger_death_burst(duration: float = 2.1) -> void:
	var d := maxf(0.8, duration)
	_death_burst = 1.0
	_death_decay = 1.0 / (d * 0.86)
	_smoke_alpha = 0.86
	_smoke_decay = 1.0 / (d * 1.12)
	_spike = maxf(_spike, 0.92)
	trigger_flash(Color(1.0, 0.36, 0.20), 0.72)
	_push_shader_params()

## Clear all active tension, blood-splatter, flash, and smoke effects cleanly
func reset_effects() -> void:
	_intensity = 0.0
	_base_tension = 0.0
	_spike = 0.0
	_flash_alpha = 0.0
	_impact_punch = 0.0
	_death_burst = 0.0
	_smoke_alpha = 0.0
	_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, 0.0)
	_push_shader_params()

func step_effect(dt: float, active_roulette: bool) -> void:
	if not active_roulette and _base_tension <= 0.001 and _spike <= 0.001 and _flash_alpha <= 0.001 and _impact_punch <= 0.001 and _death_burst <= 0.001 and _smoke_alpha <= 0.001 and _intensity <= 0.001:
		if visible:
			visible = false
		return

	_time_sec += dt
	_spike = maxf(0.0, _spike - dt * 1.3)
	_flash_alpha = maxf(0.0, _flash_alpha - dt * 2.8)
	_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha)

	if _impact_punch > 0.0:
		_impact_punch = maxf(0.0, _impact_punch - dt * _impact_decay)
	if _death_burst > 0.0:
		_death_burst = maxf(0.0, _death_burst - dt * _death_decay)
	if _smoke_alpha > 0.0:
		_smoke_alpha = maxf(0.0, _smoke_alpha - dt * _smoke_decay)

	var pulse := 0.0
	if active_roulette:
		var t_sec := float(Time.get_ticks_msec()) * 0.001
		pulse = 0.58 + sin(t_sec * TAU * 1.2) * 0.18
	var target := clampf(maxf(pulse, _base_tension) + _spike, 0.0, 1.0)
	_intensity = lerpf(_intensity, target, 1.0 - exp(-dt * 5.0))
	if _intensity < 0.001 and target <= 0.001:
		_intensity = 0.0
	_push_shader_params()

func _push_shader_params() -> void:
	var any_active := (_intensity > 0.001 or _impact_punch > 0.001 or _death_burst > 0.001 or _smoke_alpha > 0.001 or _flash_alpha > 0.001)
	visible = any_active
	if not any_active:
		return
	var sm := material as ShaderMaterial
	if sm == null:
		return
	sm.set_shader_parameter("intensity", _intensity)
	sm.set_shader_parameter("impact_punch", pow(_impact_punch, 1.35))
	sm.set_shader_parameter("impact_lethal", _impact_lethal)
	sm.set_shader_parameter("death_burst", _death_burst)
	sm.set_shader_parameter("smoke_alpha", _smoke_alpha)
	sm.set_shader_parameter("time_sec", _time_sec)
