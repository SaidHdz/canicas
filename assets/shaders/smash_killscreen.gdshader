shader_type canvas_item;

uniform vec2 impact_uv = vec2(0.5, 0.5);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 0.5625;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	if (intensity <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 d = UV - impact_uv;
		vec2 d_corr = vec2(d.x * aspect, d.y);
		float r = length(d_corr);
		float ang = atan(d_corr.y, d_corr.x);

		// Crisp anime/Smash Ultimate radial speedlines (crimson red, black ink, white flash)
		float spoke_a = floor((ang + 3.1415926) * 14.0);
		float spoke_b = floor((ang + 3.1415926) * 28.0 + 0.5);
		float ray_a = step(0.46, hash11(spoke_a));
		float ray_b = step(0.72, hash11(spoke_b));

		// Jagged lightning bolt slash across impact center
		float slash_d = abs(d_corr.y - d_corr.x * 0.48);
		float zig = (hash11(floor(r * 16.0)) - 0.5) * 0.045;
		float slash_mask = 1.0 - smoothstep(0.012, 0.030, abs(slash_d + zig));

		// Clear window directly over colliding marbles so they remain readable
		float center_cut = smoothstep(0.09, 0.21, r);
		float outer_vignette = smoothstep(0.14, 0.58, r);

		vec3 red_col = vec3(0.95, 0.08, 0.14);
		vec3 blk_col = vec3(0.04, 0.03, 0.07);
		vec3 wht_col = vec3(1.00, 0.98, 0.95);

		vec3 base = mix(blk_col, red_col, ray_a);
		base = mix(base, wht_col, ray_b * 0.85 * step(0.20, r));
		base = mix(base, wht_col, slash_mask * step(0.05, r));

		float edge_alpha = max(outer_vignette * 0.86, slash_mask * 0.92);
		float a = clamp(center_cut * edge_alpha, 0.0, 0.94) * intensity;
		COLOR = vec4(base, a);
	}
}
