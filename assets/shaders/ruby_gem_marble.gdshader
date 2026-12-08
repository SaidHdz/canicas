shader_type spatial;
render_mode unshaded;

uniform vec4 primary_color : source_color = vec4(0.90, 0.14, 0.28, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.00, 0.55, 0.24, 1.0);
uniform float facet_density : hint_range(2.0, 8.0) = 3.8;
uniform float halftone_scale : hint_range(40.0, 180.0) = 95.0;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 matona_glow : source_color = vec4(1.0, 0.42, 0.06, 0.0);

varying vec3 v_obj_pos;
varying vec3 v_obj_normal;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void voronoi3d(vec3 p, out vec3 cell_id, out float edge_dist) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec3 best_id = vec3(0.0);

	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 nb = vec3(float(x), float(y), float(z));
				vec3 rnd = hash33(i + nb);
				vec3 diff = nb + rnd * 0.85 - f;
				float d = dot(diff, diff);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					best_id = i + nb;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	cell_id = best_id;
	edge_dist = sqrt(d2) - sqrt(d1);
}

void vertex() {
	v_obj_pos = VERTEX;
	v_obj_normal = normalize(NORMAL);
}

void fragment() {
	vec3 cell_id;
	float facet_edge;
	voronoi3d(v_obj_pos * facet_density, cell_id, facet_edge);

	vec3 cell_rnd = hash33(cell_id + 7.13);
	vec3 obj_facet_n = normalize(v_obj_normal + (cell_rnd - 0.5) * 0.90);
	vec3 raw_view_fn = (VIEW_MATRIX * MODEL_MATRIX * vec4(obj_facet_n, 0.0)).xyz;
	vec3 view_facet_n = raw_view_fn / max(length(raw_view_fn), 0.0001);
	vec3 smooth_n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);

	vec3 key_dir = normalize(vec3(-0.55, 0.68, 0.48));
	vec3 bounce_dir = normalize(vec3(0.65, -0.45, 0.60));

	float key_dot = dot(view_facet_n, key_dir);
	float bounce_dot = dot(view_facet_n, bounce_dir);
	float ndotv = clamp(dot(smooth_n, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.4);

	vec3 base_c = primary_color.rgb;
	vec3 accent_c = secondary_color.rgb;
	vec3 deep_core = base_c * 0.20 + vec3(0.04, 0.02, 0.08);
	vec3 dark_tone = base_c * 0.46 + vec3(0.03, 0.01, 0.05);
	vec3 bright_rim = clamp(base_c * 1.18 + vec3(0.10), vec3(0.0), vec3(1.0));
	vec3 pale_shard = mix(base_c, vec3(1.0), 0.76);

	vec3 col = mix(deep_core, dark_tone, step(0.35, cell_rnd.x));
	col = mix(col, base_c, step(0.30, key_dot + cell_rnd.y * 0.25));

	float refract_mask = step(0.42, bounce_dot + (1.0 - ndotv) * 0.25);
	col = mix(col, bright_rim, refract_mask * 0.80);
	col = mix(col, accent_c, step(0.68, bounce_dot) * step(0.5, cell_rnd.z) * 0.85);

	vec2 ht_uv = SCREEN_UV * vec2(halftone_scale, halftone_scale * 1.77);
	float ht_dist = length(fract(ht_uv) - 0.5);
	float ht_radius = clamp((key_dot * 0.5 + fresnel * 0.6) * 0.44, 0.0, 0.40);
	float ht_dot = 1.0 - smoothstep(ht_radius - 0.05, ht_radius + 0.05, ht_dist);
	col = mix(col, bright_rim, ht_dot * 0.36 * (1.0 - step(0.75, key_dot)));

	float ridge = 1.0 - smoothstep(0.02, 0.07, facet_edge);
	col = mix(col, bright_rim, ridge * 0.28 * smoothstep(-0.1, 0.5, key_dot));

	float spec_val = dot(reflect(-key_dir, view_facet_n), view_dir);
	float secondary_shard = step(0.56, key_dot) * step(0.45, cell_rnd.y);
	float primary_shard = step(0.74, key_dot) * step(0.28, spec_val + 0.4);
	col = mix(col, pale_shard, secondary_shard * 0.85);
	col = mix(col, vec3(1.0, 1.0, 1.0), primary_shard);

	float neon_rim = smoothstep(0.56, 0.82, fresnel);
	col = mix(col, bright_rim, neon_rim * 0.88);

	col += matona_glow.rgb * matona_glow.a * fresnel * 0.70;
	col = mix(col, vec3(1.0, 0.98, 0.95), flash_amount * 0.90);

	ALBEDO = col;
}
