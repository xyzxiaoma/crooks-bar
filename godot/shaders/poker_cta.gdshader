shader_type canvas_item;
render_mode blend_mix;

// Style C 3D Beveled Crimson-Gold Poker CTA Gloss & Specular Sheen Overlay (Godot 4.3)
// Applied to an inset ColorRect child of primary CTA buttons so it enhances the StyleBoxFlat
// crimson bevel with top gloss, bottom depth curvature, and a living diagonal gold sheen
// without tinting or obscuring the button's bold text glyphs.

uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pressed_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sheen_speed : hint_range(0.0, 2.0) = 0.38;
uniform vec4 gloss_tint : source_color = vec4(1.0, 0.88, 0.58, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.16, 0.02, 0.03, 1.0);

void fragment() {
	vec2 uv = UV;

	// 1. Crisp top specular catch & domed upper-half glossy highlight
	float top_rim = (1.0 - smoothstep(0.0, 0.16, uv.y)) * mix(0.32, 0.44, hover_amount);
	float upper_dome = (1.0 - smoothstep(0.04, 0.48, uv.y)) * mix(0.14, 0.22, hover_amount);
	float top_gloss = (top_rim + upper_dome) * (1.0 - pressed_amount * 0.65);

	// 2. Lower curvature shadow bevel (keeps center clear for razor-sharp CTA text)
	float bottom_shade = smoothstep(0.56, 1.0, uv.y) * mix(0.34, 0.44, pressed_amount);

	// 3. Subtle edge vignette framing the left & right bevel shoulders
	float edge_x = abs(uv.x - 0.5) * 2.0;
	float side_shade = smoothstep(0.76, 1.0, edge_x) * 0.18;

	// 4. Periodic diagonal gold-ivory specular sheen sweep (stronger on hover)
	float phase = fract(TIME * sheen_speed);
	float sweep_pos = phase * 2.4 - 0.7;
	float diag = uv.x * 0.85 + uv.y * 0.30;
	float sheen_band = exp(-pow((diag - sweep_pos) / 0.11, 2.0));
	// Only show cleanly during the sweep pass, quiet on rest, brighter on hover
	float sheen_alpha = sheen_band * mix(0.07, 0.20, hover_amount) * (1.0 - pressed_amount);

	float hi_alpha = clamp(top_gloss + sheen_alpha, 0.0, 0.55);
	float lo_alpha = clamp(bottom_shade + side_shade, 0.0, 0.52);

	vec3 col = mix(shade_tint.rgb, gloss_tint.rgb, hi_alpha / max(0.0001, hi_alpha + lo_alpha));
	float out_alpha = clamp(max(hi_alpha, lo_alpha), 0.0, 0.55);

	COLOR = vec4(col, out_alpha * COLOR.a);
}
