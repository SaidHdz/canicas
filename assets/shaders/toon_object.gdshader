shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = true;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float shadow_tint : hint_range(0.2, 0.9) = 0.54;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.25;
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float specular_size : hint_range(0.0, 0.5) = 0.11;
uniform float ink_rim_darkness : hint_range(0.0, 1.0) = 0.42;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 matona_glow : source_color = vec4(1.0, 0.42, 0.06, 0.0);

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 base = tint_color.rgb;
	if (use_texture) {
		base *= texture(albedo_tex, uv).rgb;
	}

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float inner_ink = smoothstep(0.14, 0.26, ndotv);
	base = mix(base * (1.0 - ink_rim_darkness), base, inner_ink);

	ALBEDO = base;
	EMISSION = mix(vec3(0.0), vec3(1.0, 0.98, 0.92), flash_amount * 0.85)
		+ matona_glow.rgb * matona_glow.a * (1.0 - ndotv) * 0.65;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band1 = smoothstep(-0.08, -0.02, ndotl);
	float band2 = smoothstep(0.38, 0.44, ndotl);
	float shade = mix(shadow_tint, 0.82, band1);
	shade = mix(shade, 0.98, band2);

	// Balanced multiplier so bright yellow/lime marbles stay rich & readable without overexposure!
	vec3 lit = ALBEDO * LIGHT_COLOR * ATTENUATION * shade * 0.30;

	if (specular_size > 0.001) {
		vec3 half_vec = normalize(LIGHT + VIEW);
		float ndoth = max(0.0, dot(NORMAL, half_vec));
		float spec = smoothstep(1.0 - specular_size, 1.0 - specular_size + 0.02, ndoth * band1);
		lit += LIGHT_COLOR * spec * 0.36 * ATTENUATION;
	}

	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(0.0, 0.2, ndotl);
	float stepped_rim = step(0.38, rim) * rim_strength;
	lit += rim_color.rgb * stepped_rim * 0.18;

	DIFFUSE_LIGHT += lit;
}
