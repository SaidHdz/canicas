shader_type spatial;
// Bandas de tierra (PRUEBA, mesa del estanque): tierra café de caricatura con piedritas y motitas, más
// oscura y mojada junto al agua, pastito en la orilla de afuera. Dos tonos de luz como el resto.
uniform vec4 dirt : source_color = vec4(0.72, 0.50, 0.30, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.55, 0.36, 0.21, 1.0);
uniform vec4 wet : source_color = vec4(0.42, 0.28, 0.20, 1.0);
uniform vec4 pebble : source_color = vec4(0.86, 0.74, 0.58, 1.0);
uniform vec4 grass : source_color = vec4(0.47, 0.74, 0.33, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.55, 0.47, 0.62, 1.0);
uniform vec2 water_half = vec2(5.5, 9.5);   // orilla del agua (por dentro)
uniform float water_round = 0.8;
uniform vec2 outer_half = vec2(6.7, 10.7);  // orilla de afuera de la banda
uniform float outer_round = 1.2;
varying vec3 v_world;
varying vec3 v_nrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float sd_round_rect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float vor(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float d1 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		d1 = min(d1, length(g + hash2(i + g) - f));
	}
	return d1;
}
void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 p = v_world.xz;
	float n = noise(p * 1.3);
	vec3 col = mix(dirt.rgb, dirt_dark.rgb, smoothstep(0.45, 0.7, n) * 0.6);
	// motitas oscuras
	col = mix(col, dirt_dark.rgb * 0.85, step(0.93, hash(floor(p * 9.0))) * 0.8);
	// piedritas redondas claras
	float pb = 1.0 - smoothstep(0.13, 0.17, vor(p * 2.2));
	col = mix(col, pebble.rgb, pb * step(0.55, hash(floor(p * 2.2))));
	bool top = v_nrm.y > 0.5;
	if (top) {
		// mojado junto al agua
		float dw = sd_round_rect(p, water_half, water_round);
		col = mix(col, wet.rgb, (1.0 - smoothstep(0.05, 0.45 + n * 0.25, dw)) * 0.85);
		// pastito en la orilla de afuera (picos)
		float dout = -sd_round_rect(p, outer_half, outer_round);
		float blades = 0.16 + 0.12 * smoothstep(0.3, 0.7, noise(vec2(atan(p.y, p.x) * 60.0, 0.0)));   // pastito en mechones
		col = mix(col, grass.rgb, 1.0 - smoothstep(blades - 0.02, blades + 0.02, dout));
	} else {
		col *= 0.85;   // los costados un poco más oscuros
	}
	ALBEDO = col;
}
void light() {
	float lit = smoothstep(0.02, 0.10, dot(NORMAL, LIGHT)) * smoothstep(0.35, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += mix(shadow_tint.rgb, vec3(1.0), lit) * LIGHT_COLOR / PI;   // Godot multiplica por ALBEDO
}
