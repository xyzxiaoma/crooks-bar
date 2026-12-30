shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Volumetric wispy cigar smoke & curling O-ring shader for Crook's Bar (Godot 4.3 Forward+)
// smoke_mode:
//   0 = Billboarded volumetric curling smoke wisp (particles / drifting tendrils)
//   1 = 3D curling smoke O-ring quad (hollow curling ring with domain-warped filaments)
//   2 = 3D toroidal smoke O-ring (TorusMesh with Fresnel soft edges + periodic curl wisps)

uniform int smoke_mode : hint_range(0, 2) = 0;
uniform bool use_billboard = true;
uniform vec3 smoke_color_cool : source_color = vec3(0.72, 0.76, 0.84);
uniform vec3 smoke_color_warm : source_color = vec3(0.95, 0.82, 0.62);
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

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = rot * p * 2.03 + vec2(17.3, 9.2);
		a *= 0.50;
	}
	return v;
}

float fbm_periodic_x(vec2 p, float period_x) {
	// Seamless horizontal tiling along toroidal major ring angle
	float v = 0.0;
	float a = 0.52;
	float px = period_x;
	for (int i = 0; i < 4; i++) {
		vec2 i0 = floor(p);
		vec2 f = fract(p);
		vec2 u = f * f * (3.0 - 2.0 * f);
		float x0 = mod(i0.x, px);
		float x1 = mod(i0.x + 1.0, px);
		float a0 = hash21(vec2(x0, i0.y));
		float b0 = hash21(vec2(x1, i0.y));
		float c0 = hash21(vec2(x0, i0.y + 1.0));
		float d0 = hash21(vec2(x1, i0.y + 1.0));
		v += a * mix(mix(a0, b0, u.x), mix(c0, d0, u.x), u.y);
		p = vec2(p.x * 2.0, p.y * 2.0 + 7.1);
		px *= 2.0;
		a *= 0.50;
	}
	return v;
}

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
	float t = TIME * scroll_speed;
	float alpha_out = 0.0;
	float ridge_hi = 0.0;
	float upper_rim = clamp(1.0 - UV.y, 0.0, 1.0);

	if (smoke_mode == 0) {
		// Silky curling smoke wisp: domain-warped multi-octave FBM carving wispy ribbons (ZERO uniform blob!)
		vec2 centered = UV * 2.0 - 1.0;
		float rad = length(centered);
		vec2 p = centered * noise_scale + vec2(v_seed * 1.37, -t * 1.15);

		// Two-pass curl-like domain warp creating authentic swirling cigar tendrils
		vec2 q = vec2(
			fbm(p + vec2(0.0, -t * 0.45)),
			fbm(p + vec2(5.2, 1.3 + t * 0.35))
		);
		vec2 r_warp = vec2(
			fbm(p + warp_strength * 2.2 * q + vec2(1.7, 9.2 - t * 0.60)),
			fbm(p + warp_strength * 2.2 * q + vec2(8.3, 2.8 + t * 0.40))
		);
		float n_body = fbm(p + warp_strength * 1.85 * r_warp);
		float n_tendril = 1.0 - abs(fbm(p * 1.65 + r_warp * 1.45) * 2.0 - 1.0);
		n_tendril = pow(clamp(n_tendril, 0.0, 1.0), 1.85);

		// Distort radial silhouette heavily so NO circular outline ever reads!
		float rad_warped = rad + (n_body - 0.50) * 0.56 + (q.x - 0.50) * 0.24;
		float edge_fade = 1.0 - smoothstep(0.18, 0.94, rad_warped);

		// Carve delicate wispy holes & curling filaments that thin out with age
		float dissolve = mix(0.28, 0.62, v_age);
		float wisp_mask = smoothstep(dissolve, dissolve + 0.44, n_body * 0.66 + n_tendril * 0.54);
		float core_thin = smoothstep(0.04, 0.36, rad_warped) * 0.25 + 0.75;

		alpha_out = edge_fade * wisp_mask * core_thin * density * v_color.a;
		ridge_hi = n_tendril;
	} else if (smoke_mode == 1) {
		// Curling Smoke O-Ring Quad: crisp hollow center, swirling ring filament, soft edge dissipation
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float ang = atan(centered.y, centered.x);

		// Domain-warped ring wobble & delicate trailing wisps
		vec2 swirl_uv = vec2(cos(ang), sin(ang)) * 1.8 + vec2(v_seed, -t * 0.9);
		float warp_r = (fbm(swirl_uv * 1.55) - 0.5) * mix(0.032, 0.095, v_age);
		float thick = ring_thickness * mix(0.82, 1.55, v_age);
		float dist_ring = abs(rad - (ring_radius + warp_r));

		// Soft wispy Gaussian-like ring cross-section (completely hollow center!)
		float ring_profile = exp(-pow(dist_ring / max(0.015, thick), 1.85));
		float center_hollow = smoothstep(ring_radius * 0.24, ring_radius * 0.68, rad);
		float outer_clip = 1.0 - smoothstep(0.41, 0.495, rad);

		// Curling filament noise breaking the ring organically along its circumference
		vec2 p = centered * (noise_scale * 2.1) + vec2(v_seed * 2.1, -t * 1.35);
		vec2 q = vec2(fbm(p), fbm(p + vec2(4.1, 2.7)));
		float fil = fbm(p + warp_strength * 1.6 * q);
		float tendril = 1.0 - abs(fbm(p * 1.8 + q * 1.3) * 2.0 - 1.0);
		float breakup = smoothstep(mix(0.18, 0.54, v_age), 0.88, fil * 0.68 + tendril * 0.45);

		float age_fade = smoothstep(0.0, 0.12, v_age) * (1.0 - smoothstep(0.55, 1.0, v_age));
		alpha_out = ring_profile * center_hollow * outer_clip * breakup * age_fade * density * v_color.a;
		ridge_hi = tendril * ring_profile;
	} else {
		// 3D Toroidal Smoke Ring (TorusMesh): volumetric Fresnel softness + seamless periodic curl wisps
		float fresnel_soft = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.45);
		vec2 p = vec2(UV.x * 6.0, UV.y * 3.0 - t * 1.25 + v_seed);
		float n1 = fbm_periodic_x(p, 6.0);
		float n2 = fbm_periodic_x(p * 2.0 + vec2(n1 * 1.4, -t * 0.65), 12.0);
		float tendril = 1.0 - abs(n2 * 2.0 - 1.0);
		float breakup = smoothstep(mix(0.22, 0.58, v_age), 0.86, n1 * 0.62 + tendril * 0.52);
		float age_fade = smoothstep(0.0, 0.12, v_age) * (1.0 - smoothstep(0.52, 1.0, v_age));
		alpha_out = fresnel_soft * breakup * age_fade * density * v_color.a;
		ridge_hi = tendril;
		upper_rim = clamp(normalize(NORMAL).y * 0.5 + 0.5, 0.0, 1.0);
	}

	// Warm overhead speakeasy pendant lantern rim tinting (table center lantern at (0, 2.32, -0.05))
	float lantern_prox = 1.0 - clamp(length(v_world_pos - vec3(0.0, 1.95, 0.0)) / 2.8, 0.0, 1.0);
	float warm_mix = clamp((upper_rim * 0.52 + ridge_hi * 0.28 + lantern_prox * 0.35) * lantern_rim_strength, 0.0, 0.88);
	vec3 col = mix(smoke_color_cool, smoke_color_warm, warm_mix) * v_color.rgb;

	ALBEDO = col;
	ALPHA = clamp(alpha_out, 0.0, 0.52);
}
