shader_type spatial;
// Tapete de agua de caricatura (PRUEBA, mesa del estanque con patos): la mesa es agua y las bandas son de
// tierra. Estilo turquesa: líneas de luz onduladas que se mueven (reflejos del fondo), brillitos que
// parpadean, orilla dibujada con líneas blancas delgadas que siguen la forma (una pegada y otra separada)
// y agua más clarita junto a la orilla. Los hoyos son remolinos. No cambia cómo ruedan las canicas.
// Orillas: el rectángulo de la mesa (por dentro si inside_table) y círculos (rocas, canicas, patos).

uniform vec4 deep : source_color = vec4(0.16, 0.58, 0.68, 1.0);
uniform vec4 light_water : source_color = vec4(0.30, 0.72, 0.78, 1.0);
uniform vec4 shallow : source_color = vec4(0.48, 0.84, 0.84, 1.0);
uniform vec4 caustic_color : source_color = vec4(0.62, 0.93, 0.92, 1.0);
uniform vec4 line_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.55, 0.62, 0.80, 1.0);
uniform vec2 rect_half = vec2(6.0, 10.0);   // la mesa (centrada en el origen)
uniform float rect_round = 0.8;
uniform bool inside_table = true;           // el agua va dentro de la mesa (la orilla es la banda)
uniform vec4 circles[16];                   // xy = centro (x, z), z = radio
uniform int circle_count = 0;
uniform vec4 pockets[8];                    // hoyos = remolinos: xy = centro, z = radio
uniform int pocket_count = 0;
uniform float caustic_scale = 0.36;
uniform float line_gap = 0.32;              // separación de la segunda línea de la orilla

varying vec3 v_world;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { v += a * noise(p); p *= 2.02; a *= 0.5; }
	return v;
}
float sd_round_rect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
// líneas de luz: orillas de celdas, torcidas con ruido para que se vean onduladas
float caustic(vec2 p, float t) {
	p += vec2(fbm(p * 0.7 + t * 0.15), fbm(p * 0.7 - t * 0.12 + 4.0)) * 1.4;
	vec2 i = floor(p), f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = hash2(i + g);
		o = 0.5 + 0.4 * sin(t * 0.5 + 6.2831 * o);
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return 1.0 - smoothstep(0.0, 0.11, d2 - d1);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	// distancia a la orilla más cercana
	float d = sd_round_rect(p, rect_half, rect_round);
	if (inside_table) {
		d = -d;
	}
	for (int k = 0; k < 16; k++) {
		if (k >= circle_count) break;
		d = min(d, length(p - circles[k].xy) - circles[k].z);
	}
	// color base con manchas suaves
	float n = fbm(p * 0.12 + vec2(TIME * 0.01, 0.0));
	vec3 col = mix(deep.rgb, light_water.rgb, smoothstep(0.3, 0.75, n));
	// reflejos ondulados (dos capas que se mueven distinto)
	float c1 = caustic(p * caustic_scale, TIME);
	float c2 = caustic(p * caustic_scale * 1.9 + 11.0, TIME * 1.3) * 0.7;
	col = mix(col, caustic_color.rgb, clamp(c1 * 0.45 + c2 * 0.22, 0.0, 1.0));
	// agua clarita junto a la orilla (dentro de las líneas)
	float wob = (noise(p * 2.0 + TIME * 0.3) - 0.5) * 0.06;
	col = mix(col, shallow.rgb, (1.0 - smoothstep(0.0, line_gap + 0.05 + wob, d)) * 0.75);
	// líneas blancas de la orilla: una pegada y otra separada que sigue la forma
	float l1 = 1.0 - smoothstep(0.035, 0.06, abs(d - 0.04));
	float l2 = 1.0 - smoothstep(0.022, 0.045, abs(d - (line_gap + wob)));
	float l3 = (1.0 - smoothstep(0.015, 0.035, abs(d - (line_gap * 2.2 + wob * 1.5)))) * step(0.45, noise(p * 1.5 + TIME * 0.2));
	col = mix(col, line_color.rgb, clamp(l1 + l2 * 0.95 + l3 * 0.55, 0.0, 1.0) * step(-0.02, d));
	// brillitos: puntos y estrellitas que parpadean
	vec2 gp = p * 3.0;
	vec2 cell = floor(gp);
	vec2 f = fract(gp) - 0.5 - (hash2(cell) - 0.5) * 0.6;
	float h = hash(cell);
	float tw = smoothstep(0.75, 1.0, sin(TIME * (1.2 + h * 2.5) + h * 40.0));
	float dotg = (1.0 - smoothstep(0.03, 0.06, length(f))) * step(0.86, h);
	float star = (max(0.0, 1.0 - abs(f.x) * 30.0 - abs(f.y) * 4.0) + max(0.0, 1.0 - abs(f.y) * 30.0 - abs(f.x) * 4.0)) * step(0.985, h);
	col = mix(col, vec3(1.0), clamp((dotg * 0.8 + star) * tw, 0.0, 1.0));
	// sombras de nube suaves
	float cloud = smoothstep(0.55, 0.65, fbm(p * 0.05 + vec2(TIME * 0.02, TIME * 0.01)));
	col *= 1.0 - 0.10 * cloud;
	// hoyos: remolinos (más hondo alrededor, espiral blanca girando y centro oscuro)
	for (int k = 0; k < 8; k++) {
		if (k >= pocket_count) break;
		vec2 v = p - pockets[k].xy;
		float R = pockets[k].z;
		float r = length(v);
		if (r < R * 2.2) {
			float a = atan(v.y, v.x);
			col = mix(col, deep.rgb * 0.7, (1.0 - smoothstep(R * 0.6, R * 2.2, r)) * 0.7);
			float sp = sin(a * 3.0 + log(max(r, 0.01)) * 5.0 + TIME * 5.0);
			float arm = smoothstep(0.6, 0.9, sp) * smoothstep(R * 0.45, R * 0.75, r) * (1.0 - smoothstep(R * 1.3, R * 2.0, r));
			col = mix(col, line_color.rgb, arm * 0.85);
			col = mix(col, vec3(0.03, 0.16, 0.22), 1.0 - smoothstep(R * 0.42, R * 0.52, r));
		}
	}
	ALBEDO = col;
}

void light() {
	float lit = smoothstep(0.35, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += mix(shadow_tint.rgb, vec3(1.0), lit) * LIGHT_COLOR / PI;   // Godot multiplica por ALBEDO al final
}
