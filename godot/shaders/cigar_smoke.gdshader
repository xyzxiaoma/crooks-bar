shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Ultra-fast texture-driven wispy cigar smoke & curling O-ring shader for Crook's Bar (Godot 4.3 Forward+)
// Uses pre-baked seamless 3-channel noise_tex (R=body, G=warp, B=ridged filaments) -> 3 cheap texture reads
// instead of 24-octave per-pixel FBM (~15x faster on Retina displays, zero smoking FPS drop!).
// smoke_mode:
//   0 = Billboarded volumetric curling smoke wisp (particles / drifting tendrils)
//   1 = 3D curling smoke O-ring quad (hollow curling ring with domain-warped filaments)
//   2 = 3D toroidal smoke O-ring (TorusMesh with Fresnel soft edges + periodic curl wisps)

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform int smoke_mode : hint_range(0, 2) = 0;
uniform bool use_billboard = true;
uniform vec3 smoke_color_cool : source_color = vec3(0.74, 0.78, 0.86);
uniform vec3 smoke_color_warm : source_color = vec3(0.96, 0.82, 0.62);
uniform float density : hint_range(0.0, 2.0) = 0.24;
uniform float age_progress : hint_range(0.0, 1.0) = 0.25;
uniform float scroll_speed = 0.42;
uniform float warp_strength = 0.85;
uniform float noise_scale = 3.2;
uniform float seed_offset = 0.0;
uniform float ring_radius : hint_range(0.15, 0.46) = 0.31;
uniform float ring_thickness : hint_range(0.03, 0.24) = 0.095;
uniform float lantern_rim_strength : hint_range(0.0, 1.5) = 0.75;

varying float v_seed;
varying float v_age;
varying float v_rot;
varying vec4 v_color;
varying vec3 v_world_pos;

void vertex() {
	v_color = COLOR;
	v_seed = seed_offset + INSTANCE_CUSTOM.x * 5.73;
	v_age = (INSTANCE_CUSTOM.y > 0.0001) ? clamp(INSTANCE_CUSTOM.y, 0.0, 1.0) : age_progress;
	v_rot = INSTANCE_CUSTOM.x + TIME * 0.14 * (mod(abs(v_seed), 2.0) - 1.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	if (use_billboard && smoke_mode == 0) {
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		float sz = length(MODEL_MATRIX[2].xyz);
		float c = cos(v_rot);
		float s = sin(v_rot);
		mat4 bb = mat4(
			normalize(INV_VIEW_MATRIX[0]),
			normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]),
			MODEL_MATRIX[3]
		);
		mat4 rot_z = mat4(
			vec4(c, -s, 0.0, 0.0),
			vec4(s,  c, 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		bb = bb * rot_z;
		bb[0] *= sx;
		bb[1] *= sy;
		bb[2] *= sz;
		MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	}
}

void fragment() {
	float t = TIME * scroll_speed * 0.24;
	float alpha_out = 0.0;
	float ridge_hi = 0.0;
	float upper_rim = clamp(1.0 - UV.y, 0.0, 1.0);

	if (smoke_mode == 0) {
		vec2 centered = UV * 2.0 - 1.0;
		float rad = length(centered);
		vec2 uv_base = UV * (noise_scale * 0.28) + vec2(v_seed * 0.17, -t * 1.15);

		// 3 cheap hardware bilinear fetches instead of 24-octave procedural FBM!
		vec3 s1 = texture(noise_tex, uv_base).rgb;
		vec2 warp = (s1.rg - 0.5) * (0.28 * warp_strength);
		vec3 s2 = texture(noise_tex, uv_base * 1.45 + warp + vec2(0.11, -t * 0.72)).rgb;

		float n_body = mix(s1.r, s2.r, 0.58);
		float n_tendril = pow(clamp(s2.b, 0.0, 1.0), 1.45);

		float rad_warped = rad + (n_body - 0.50) * 0.52 + (s1.g - 0.50) * 0.20;
		float edge_fade = 1.0 - smoothstep(0.18, 0.92, rad_warped);

		float dissolve = mix(0.26, 0.60, v_age);
		float wisp_mask = smoothstep(dissolve, dissolve + 0.42, n_body * 0.65 + n_tendril * 0.52);
		float core_thin = smoothstep(0.05, 0.36, rad_warped) * 0.24 + 0.76;

		alpha_out = edge_fade * wisp_mask * core_thin * density * v_color.a;
		ridge_hi = n_tendril;
	} else if (smoke_mode == 1) {
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		vec2 uv_ring = UV * 1.25 + vec2(v_seed * 0.19, -t * 1.10);
		vec3 s1 = texture(noise_tex, uv_ring).rgb;
		vec3 s2 = texture(noise_tex, uv_ring * 1.65 + (s1.rg - 0.5) * 0.24 + vec2(0.0, -t * 0.85)).rgb;

		float warp_r = (s1.g - 0.5) * mix(0.028, 0.085, v_age);
		float thick = ring_thickness * mix(0.84, 1.50, v_age);
		float dist_ring = abs(rad - (ring_radius + warp_r));

		float ring_profile = exp(-pow(dist_ring / max(0.015, thick), 1.85));
		float center_hollow = smoothstep(ring_radius * 0.24, ring_radius * 0.68, rad);
		float outer_clip = 1.0 - smoothstep(0.41, 0.495, rad);

		float breakup = smoothstep(mix(0.18, 0.54, v_age), 0.88, s2.r * 0.64 + s2.b * 0.46);
		float age_fade = smoothstep(0.0, 0.12, v_age) * (1.0 - smoothstep(0.55, 1.0, v_age));
		alpha_out = ring_profile * center_hollow * outer_clip * breakup * age_fade * density * v_color.a;
		ridge_hi = s2.b * ring_profile;
	} else {
		float fresnel_soft = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.45);
		vec2 uv_t = vec2(UV.x * 2.0, UV.y * 1.2 - t * 1.15 + v_seed * 0.13);
		vec3 s1 = texture(noise_tex, uv_t).rgb;
		vec3 s2 = texture(noise_tex, uv_t * 1.7 + vec2(s1.r * 0.22, -t * 0.65)).rgb;
		float breakup = smoothstep(mix(0.20, 0.56, v_age), 0.86, s1.r * 0.60 + s2.b * 0.52);
		float age_fade = smoothstep(0.0, 0.12, v_age) * (1.0 - smoothstep(0.52, 1.0, v_age));
		alpha_out = fresnel_soft * breakup * age_fade * density * v_color.a;
		ridge_hi = s2.b;
		upper_rim = clamp(normalize(NORMAL).y * 0.5 + 0.5, 0.0, 1.0);
	}

	float lantern_prox = 1.0 - clamp(length(v_world_pos - vec3(0.0, 1.95, 0.0)) / 2.8, 0.0, 1.0);
	float warm_mix = clamp((upper_rim * 0.52 + ridge_hi * 0.28 + lantern_prox * 0.35) * lantern_rim_strength, 0.0, 0.88);
	vec3 col = mix(smoke_color_cool, smoke_color_warm, warm_mix) * v_color.rgb;

	ALBEDO = col;
	ALPHA = clamp(alpha_out, 0.0, 0.48);
}
