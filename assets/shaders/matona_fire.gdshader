shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float time_speed : hint_range(0.5, 4.0) = 1.55;
uniform vec2 flame_lean = vec2(0.0, 0.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.84, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.80, 0.26, 1.0);
uniform vec4 outer_color : source_color = vec4(0.95, 0.40, 0.11, 1.0);
uniform vec4 rim_ink_color : source_color = vec4(0.42, 0.12, 0.10, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p *= 2.08;
		amp *= 0.5;
	}
	return v;
}

float bubble_erosion(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float min_d = 1.5;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 pt = vec2(hash21(i + nb), hash21(i + nb + 17.3)) * 0.75 + 0.125;
			min_d = min(min_d, length(nb + pt - f));
		}
	}
	return min_d;
}

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);

	float h = clamp(VERTEX.y + 0.5, 0.0, 1.5);
	vec2 scale_xy = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec2 local_p = VERTEX.xy * scale_xy;
	local_p.x += flame_lean.x * h * h * 0.75;
	local_p.y += flame_lean.y * h * 0.20;

	// Sit slightly BEHIND the marble's front hemisphere (-cam_fwd * 0.08) with Z-depth testing active
	// so the marble sphere stays 100% visible in the center while flames hug its rim & rise above!
	vec3 world_pos = world_origin + cam_right * local_p.x + cam_up * local_p.y - cam_fwd * 0.08;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_pos, 1.0);
}

void fragment() {
	float t = TIME * time_speed;
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float x = (UV.x - 0.5) * 2.2;

	// Sinuous 2D animated S-curve spine above the marble
	float sway = sin(h * 5.4 - t * 4.2) * (h * h * 0.28) + cos(h * 9.0 - t * 6.5) * (h * 0.05);
	float dx = abs(x - sway);

	// Wide lower cradle that wraps around left & right sides of the marble, tapering into top wisp
	float bottom_cup = smoothstep(0.02, 0.18, h);
	float taper = pow(clamp(1.0 - h * 0.96, 0.0, 1.0), 0.78);
	float ring_wrap = 0.26 * exp(-pow((h - 0.26) * 4.2, 2.0));
	float belly = 0.62 * bottom_cup * taper + ring_wrap;

	float n = fbm(vec2(x * 2.3, h * 3.4 - t * 2.3));
	float bubbles = bubble_erosion(vec2(x * 2.7, h * 3.7 - t * 2.7));
	float notch = (1.0 - smoothstep(0.18, 0.43, bubbles)) * smoothstep(0.22, 0.70, h) * 0.34;

	float raw_heat = 1.0 - (dx / max(belly, 0.04)) * 0.55;
	float heat = raw_heat + (n - 0.48) * (0.26 + h * 0.32) - notch;
	heat *= smoothstep(0.01, 0.10, h) * smoothstep(1.0, 0.85, h);

	// Soft inner window over the marble's core so even translucent edges never wash out the marble face
	float marble_dist = length(vec2(x * 0.95, (h - 0.25) * 1.35));
	float center_keepout = smoothstep(0.28, 0.46, marble_dist);
	heat *= mix(0.35, 1.0, center_keepout);

	// Detached rising cartoon ember droplet at the tip
	float ember_cycle = fract(t * 0.62);
	float ember_h = mix(0.70, 0.94, ember_cycle);
	float ember_x = sin(ember_h * 5.4 - t * 4.2) * 0.20;
	float ember_r = mix(0.075, 0.015, ember_cycle);
	float ember_d = length(vec2((x - ember_x) * 0.9, (h - ember_h) * 1.15));
	float ember_heat = smoothstep(ember_r, ember_r * 0.2, ember_d) * 0.80;
	heat = max(heat, ember_heat);

	// Crisp 2D cel-shaded bands (warm dark rim -> tangerine -> golden yellow -> cream core)
	float rim_band = smoothstep(0.41, 0.435, heat);
	float outer_band = smoothstep(0.45, 0.48, heat);
	float mid_band = smoothstep(0.60, 0.63, heat);
	float core_band = smoothstep(0.75, 0.78, heat);

	vec3 col = rim_ink_color.rgb;
	col = mix(col, outer_color.rgb, outer_band);
	col = mix(col, mid_color.rgb, mid_band);
	col = mix(col, core_color.rgb, core_band);

	ALBEDO = col;
	ALPHA = rim_band * 0.96;
}
