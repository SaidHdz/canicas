shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform sampler2D grid_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 earth_light : source_color = vec4(0.59, 0.46, 0.34, 1.0);
uniform vec4 earth_mid : source_color = vec4(0.53, 0.41, 0.30, 1.0);
uniform vec4 earth_dark : source_color = vec4(0.47, 0.36, 0.26, 1.0);
uniform vec4 pit_bottom_color : source_color = vec4(0.17, 0.11, 0.08, 1.0);
uniform vec4 pit_lip_color : source_color = vec4(0.66, 0.53, 0.39, 1.0);
uniform vec4 mud_color : source_color = vec4(0.30, 0.21, 0.15, 1.0);
uniform vec2 pit_center = vec2(0.0, 0.0);
uniform float pit_radius : hint_range(0.5, 4.0) = 1.15;
uniform float pit_depth = 0.52;
uniform vec2 mud_center = vec2(999.0, 999.0);
uniform float mud_radius = 1.85;
uniform float raya_z = 14.6;

varying vec3 v_local_pos;

float sample_pit_h(vec2 wp) {
	float r = length(wp - pit_center);
	float h = 0.0;
	if (r < pit_radius) {
		float t = r / pit_radius;
		h -= pit_depth * 0.5 * (1.0 + cos(3.14159265 * t));
	}
	float lip = exp(-pow((r - pit_radius * 1.06) / 0.20, 2.0)) * 0.05;
	return h + lip;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p *= 2.15;
		a *= 0.45;
	}
	return v;
}

void vertex() {
	vec2 wp = VERTEX.xz;
	float h = sample_pit_h(wp);
	VERTEX.y = h;
	float eps = 0.08;
	float hx = sample_pit_h(wp + vec2(eps, 0.0));
	float hz = sample_pit_h(wp + vec2(0.0, eps));
	NORMAL = normalize(vec3(h - hx, eps, h - hz));
	v_local_pos = VERTEX;
}

void fragment() {
	vec2 wp = v_local_pos.xz;
	float r_pit = length(wp - pit_center);

	float macro = fbm(wp * 0.40);
	float pebbles = vnoise(wp * 3.8);
	float grain = hash21(floor(wp * 22.0));

	vec3 soil = mix(earth_dark.rgb, earth_mid.rgb, smoothstep(0.25, 0.65, macro));
	soil = mix(soil, earth_light.rgb, smoothstep(0.55, 0.85, macro * 0.7 + pebbles * 0.3));
	soil = mix(soil, earth_dark.rgb * 0.88, step(0.96, grain) * 0.35);
	soil = mix(soil, pit_lip_color.rgb, step(0.978, pebbles) * 0.22);

	vec3 g_tex = texture(grid_tex, wp * 0.125).rgb;
	soil = mix(soil, soil * (0.90 + g_tex * 0.16), 0.22);

	// Mud / Heavy Wet Sand Braking Patch (organic wavy edge + crisp cel outline)
	float mud_wave = sin(atan(wp.y - mud_center.y, wp.x - mud_center.x) * 5.0) * 0.14;
	float r_mud = length(wp - mud_center) + mud_wave;
	if (r_mud < mud_radius + 0.08) {
		float mud_fill = 1.0 - smoothstep(mud_radius - 0.05, mud_radius + 0.02, r_mud);
		float mud_rim = exp(-pow((r_mud - mud_radius) / 0.05, 2.0));
		soil = mix(soil, mud_color.rgb, mud_fill * 0.88);
		soil = mix(soil, vec3(0.16, 0.11, 0.08), mud_rim * 0.65);
	}

	// Starting throw line ("LA RAYA") near South end so players see the shared launch zone
	float raya_mask = (1.0 - smoothstep(0.04, 0.08, abs(wp.y - raya_z))) * step(abs(wp.x), 6.5);
	soil = mix(soil, vec3(0.86, 0.78, 0.64), raya_mask * 0.55);

	// Raised packed-dirt lip + crisp dark rim ring + deep shaded Pozo interior at dynamic pit_center
	float lip_band = exp(-pow((r_pit - pit_radius * 1.04) / 0.22, 2.0));
	soil = mix(soil, pit_lip_color.rgb, lip_band * 0.60);

	float rim_ink = exp(-pow((r_pit - pit_radius) / 0.055, 2.0));
	soil = mix(soil, vec3(0.18, 0.12, 0.09), rim_ink * 0.75);

	if (r_pit < pit_radius) {
		float depth_t = 1.0 - clamp(r_pit / pit_radius, 0.0, 1.0);
		soil = mix(soil, pit_bottom_color.rgb, smoothstep(0.0, 0.82, depth_t) * 0.90);
	}

	ALBEDO = soil;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.05, 0.08, ndotl) * smoothstep(0.35, 0.65, ATTENUATION);
	float shade = mix(0.68, 1.0, band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * shade * 0.32;
}
