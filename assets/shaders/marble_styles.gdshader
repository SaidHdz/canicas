shader_type spatial;
render_mode unshaded;

// 0 = Trebol (Cat's Eye), 1 = Cristalina (Clear Bubble Glass), 2 = Cromada (Metallic Mirror),
// 3 = Lechera (Porcelain Swirl), 4 = Galaxia (Nebula Stars), 5 = Ambar (Honey Resin)
uniform int style_mode = 0;
uniform vec4 primary_color : source_color = vec4(0.16, 0.48, 0.96, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.52, 0.90, 1.00, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 matona_glow : source_color = vec4(1.0, 0.42, 0.06, 0.0);

varying vec3 v_obj_pos;
varying vec3 v_obj_normal;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash33(i).x;
	float n100 = hash33(i + vec3(1, 0, 0)).x;
	float n010 = hash33(i + vec3(0, 1, 0)).x;
	float n110 = hash33(i + vec3(1, 1, 0)).x;
	float n001 = hash33(i + vec3(0, 0, 1)).x;
	float n101 = hash33(i + vec3(1, 0, 1)).x;
	float n011 = hash33(i + vec3(0, 1, 1)).x;
	float n111 = hash33(i + vec3(1, 1, 1)).x;
	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

void vertex() {
	v_obj_pos = VERTEX / 0.58; // Normalize to unit sphere [-1..1]
	v_obj_normal = normalize(NORMAL);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 key_dir = normalize(vec3(-0.52, 0.72, 0.46));
	vec3 opp_dir = normalize(vec3(0.50, -0.62, 0.60));

	float ndotv = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.5);
	float ndotl = dot(n, key_dir);
	vec3 half_v = normalize(key_dir + v);
	float ndoth = max(0.0, dot(n, half_v));

	// Object-space view ray for volumetric interior effects (clover petals, bubbles, stars)
	vec3 world_into = -normalize((INV_VIEW_MATRIX * vec4(v, 0.0)).xyz);
	vec3 raw_obj_ray = (vec4(world_into, 0.0) * MODEL_MATRIX).xyz;
	vec3 obj_ray = raw_obj_ray / max(length(raw_obj_ray), 0.0001);

	// Crisp glass specular window highlight
	float spec_main = smoothstep(0.92, 0.945, ndoth);
	float spec_sub = smoothstep(0.84, 0.865, max(0.0, dot(n, normalize(opp_dir + v)))) * 0.35;

	vec3 p_col = primary_color.rgb;
	vec3 s_col = secondary_color.rgb;
	vec3 col = p_col;

	if (style_mode == 0) {
		// 0: TRÉBOL / OJO DE GATO (Clear crystal outer shell + 3D twisted internal 3-petal ribbon!)
		vec3 glass_tint = mix(vec3(0.84, 0.95, 0.94), p_col, 0.22);
		float caustic = pow(max(0.0, dot(n, opp_dir)), 2.8);
		col = glass_tint * mix(0.32, 0.68, smoothstep(-0.3, 0.6, ndotl));
		col += glass_tint * caustic * 0.55;

		// Raymarch 4 steps through inner sphere to render twisted 3-leaf clover core!
		float petal_accum = 0.0;
		vec3 petal_col = p_col;
		for (int s = 1; s <= 4; s++) {
			float dist = float(s) * 0.32;
			vec3 sample_p = v_obj_pos + obj_ray * dist;
			float r_in = length(sample_p);
			if (r_in < 0.76) {
				float twist = sample_p.y * 2.8;
				float ang = atan(sample_p.z, sample_p.x) + twist;
				float radial = length(sample_p.xz);
				// 3-lobed clover cross-section
				float lobe = abs(cos(ang * 1.5)) * 0.52 * (1.0 - sample_p.y * sample_p.y * 0.65);
				float hit_petal = 1.0 - smoothstep(lobe - 0.08, lobe + 0.06, radial);
				if (hit_petal > 0.01) {
					petal_accum = max(petal_accum, hit_petal * (1.0 - r_in * 0.35));
					petal_col = mix(p_col, s_col, smoothstep(0.0, 0.45, radial));
				}
			}
		}
		float stepped_petal = smoothstep(0.28, 0.48, petal_accum);
		col = mix(col, petal_col * mix(0.75, 1.22, smoothstep(-0.2, 0.6, ndotl)), stepped_petal * 0.94);
		col = mix(col, mix(glass_tint, vec3(1.0), 0.55), smoothstep(0.55, 0.88, fresnel) * 0.72);
		col = mix(col, vec3(1.0), clamp(spec_main + spec_sub, 0.0, 1.0));
	}
	else if (style_mode == 1) {
		// 1: CRISTALINA (Pure refractive colored glass + internal caustic focal glow + 3D air bubbles!)
		float caustic_focus = pow(max(0.0, dot(n, opp_dir)), 2.2);
		vec3 deep_glass = p_col * 0.28 + vec3(0.02, 0.04, 0.07);
		col = mix(deep_glass, p_col * 0.85, smoothstep(-0.2, 0.55, caustic_focus));
		// Bright internal caustic crescent on shadow/exit side (authentic glass marble optics!)
		float hot_caustic = smoothstep(0.58, 0.78, caustic_focus);
		col = mix(col, mix(s_col, vec3(1.0), 0.55), hot_caustic * 0.88);

		// Suspended 3D micro-bubbles inside the glass
		float bubble_glint = 0.0;
		for (int b = 1; b <= 3; b++) {
			vec3 bp = (v_obj_pos + obj_ray * (float(b) * 0.34)) * 3.6;
			vec3 bi = floor(bp);
			vec3 bf = fract(bp);
			vec3 rnd = hash33(bi + float(b) * 11.0);
			if (rnd.z > 0.52) {
				float bd = length(bf - (rnd * 0.5 + 0.25));
				float br = mix(0.06, 0.14, rnd.x);
				float ring = smoothstep(br + 0.03, br, bd) * (0.4 + 0.6 * smoothstep(br * 0.4, br, bd));
				bubble_glint = max(bubble_glint, ring);
			}
		}
		col = mix(col, mix(s_col, vec3(1.0), 0.75), bubble_glint * (1.0 - fresnel) * 0.85);
		col = mix(col, mix(p_col, vec3(1.0), 0.45), smoothstep(0.52, 0.86, fresnel) * 0.78);
		col = mix(col, vec3(1.0), clamp(spec_main + spec_sub, 0.0, 1.0));
	}
	else if (style_mode == 2) {
		// 2: CROMADA (Stylized anime metallic mirror ball!)
		vec3 refl_view = reflect(-v, n);
		vec3 refl_world = normalize((INV_VIEW_MATRIX * vec4(refl_view, 0.0)).xyz);
		// Warped horizon reflection bands for liquid-mercury / steel ball bearing look
		float horizon = refl_world.y + sin(refl_world.x * 3.0 + v_obj_pos.z * 1.5) * 0.08;
		vec3 sky_hi = mix(vec3(0.92, 0.96, 1.0), p_col, 0.35);
		vec3 sky_mid = mix(vec3(0.58, 0.68, 0.82), p_col, 0.58);
		vec3 dark_band = p_col * 0.16 + vec3(0.04, 0.04, 0.07);
		vec3 earth_bounce = mix(vec3(0.68, 0.52, 0.36), s_col, 0.45);

		col = earth_bounce;
		col = mix(col, dark_band, smoothstep(-0.18, -0.06, horizon));
		col = mix(col, sky_mid, smoothstep(0.04, 0.12, horizon));
		col = mix(col, sky_hi, smoothstep(0.42, 0.52, horizon));

		float chrome_spec = smoothstep(0.88, 0.91, ndoth);
		col = mix(col, vec3(1.0), chrome_spec);
		col = mix(col, sky_hi, smoothstep(0.62, 0.88, fresnel) * 0.65);
	}
	else if (style_mode == 3) {
		// 3: LECHERA (Opaque porcelain milk-glass with bold marbled agate ribbons!)
		vec3 p = v_obj_pos * 2.1;
		float w1 = noise3d(p + vec3(noise3d(p * 1.4) * 1.6));
		float w2 = noise3d(p * 1.8 - vec3(w1 * 1.5));
		vec3 milk = vec3(0.96, 0.93, 0.87);
		col = milk;
		col = mix(col, p_col, smoothstep(0.42, 0.49, w1));
		col = mix(col, s_col, smoothstep(0.60, 0.66, w2) * 0.88);

		// Cel-shaded 3-band lighting on opaque ceramic
		float b1 = smoothstep(-0.10, -0.02, ndotl);
		float b2 = smoothstep(0.42, 0.48, ndotl);
		float shade = mix(0.56, 0.88, b1);
		shade = mix(shade, 1.04, b2);
		col *= shade;
		col = mix(col, vec3(1.0, 0.98, 0.94), spec_main * 0.90);
	}
	else if (style_mode == 4) {
		// 4: GALAXIA (Deep cosmic core with swirling nebula & twinkling 3D stars!)
		vec3 gp = v_obj_pos * 2.3 + obj_ray * 0.35;
		float neb1 = noise3d(gp);
		float neb2 = noise3d(gp * 2.2 + 4.1);
		vec3 space_bg = vec3(0.05, 0.04, 0.11);
		col = mix(space_bg, p_col * 0.88, smoothstep(0.36, 0.68, neb1));
		col = mix(col, s_col, smoothstep(0.55, 0.80, neb1 * 0.6 + neb2 * 0.5) * 0.85);

		// Crisp internal starlight flecks
		vec3 sp = (v_obj_pos + obj_ray * 0.45) * 9.0;
		vec3 sr = hash33(floor(sp));
		float sd = length(fract(sp) - 0.5);
		float star = step(0.86, sr.x) * (1.0 - smoothstep(0.06, 0.16, sd));
		col = mix(col, vec3(1.0, 0.98, 0.90), star);
		col = mix(col, mix(p_col, s_col, 0.5), smoothstep(0.56, 0.86, fresnel) * 0.65);
		col = mix(col, vec3(1.0), spec_main * 0.92);
	}
	else {
		// 5: ÁMBAR (Warm glowing translucent honey-resin with golden inclusions!)
		float backlight = pow(max(0.0, dot(n, opp_dir)), 1.6);
		float core_depth = pow(ndotv, 1.4);
		col = mix(p_col * 0.42, p_col, core_depth);
		col = mix(col, s_col * 1.08, smoothstep(0.25, 0.75, backlight * 0.7 + core_depth * 0.4));

		vec3 fp = (v_obj_pos + obj_ray * 0.3) * 5.2;
		vec3 fr = hash33(floor(fp));
		float fleck = step(0.88, fr.y) * (1.0 - smoothstep(0.08, 0.22, length(fract(fp) - 0.5)));
		col = mix(col, s_col * 1.25, fleck * 0.75);
		col = mix(col, p_col * 0.55, smoothstep(0.62, 0.88, fresnel) * 0.65);
		col = mix(col, vec3(1.0, 0.97, 0.88), clamp(spec_main + spec_sub, 0.0, 1.0));
	}

	col += matona_glow.rgb * matona_glow.a * fresnel * 0.70;
	col = mix(col, vec3(1.0, 0.98, 0.95), flash_amount * 0.90);
	ALBEDO = col;
}
