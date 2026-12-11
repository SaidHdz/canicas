shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_opaque;
// Hoyo de la mesa (un cuadrito por hoyo, en MultiMesh). INSTANCE_CUSTOM.r = tapa (0 abierto, 1 cerrado).
// Lleva un aro con contorno de tinta por dentro y por fuera (bordeado).
// cap = true: copia que va encima de la banda; solo se dibuja FUERA del tapete, entre band_min y band_max
// de distancia a la orilla (una copia para el cojín bajito y otra para los ladrillos), así el hoyo se ve
// recortado en la banda en vez de quedar escondido abajo.
uniform vec4 lip_color : source_color = vec4(0.28, 0.21, 0.38, 1.0);
uniform vec4 ink_color : source_color = vec4(0.12, 0.07, 0.07, 1.0);
uniform vec4 lid_color : source_color = vec4(0.86, 0.62, 0.30, 1.0);
uniform float radius = 1.1;
uniform float half_size = 1.6;
uniform bool cap = false;
uniform vec2 felt_poly[64];
uniform int felt_n = 0;
uniform float band_min = 0.0;
uniform float band_max = 99.0;
varying float lid;
varying vec2 v_xz;

// distancia a la orilla del tapete; negativa si está adentro
float felt_dist(vec2 q) {
	bool inside = false;
	float dmin = 99.0;
	int n = min(felt_n, 64);
	for (int i = 0; i < 64; i++) {
		if (i >= n) break;
		vec2 a = felt_poly[i];
		vec2 b = felt_poly[(i + 1) % n];
		if ((a.y > q.y) != (b.y > q.y) && q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x) {
			inside = !inside;
		}
		vec2 pa = q - a;
		vec2 ba = b - a;
		float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
		dmin = min(dmin, length(pa - ba * h));
	}
	return inside ? -dmin : dmin;
}

void vertex() {
	lid = INSTANCE_CUSTOM.r;
	v_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	float aa = fwidth(r) * 1.2;
	float outer = radius * 1.12 + 0.17;
	if (r > outer) { discard; }
	if (cap) {
		float fd = felt_dist(v_xz);
		if (fd < band_min || fd > band_max) { discard; }
	}
	// aro con un poquito de volumen: más claro del lado de arriba
	float side = dot(p / max(r, 0.001), vec2(-0.6, -0.8));
	vec3 c = lip_color.rgb * (1.0 + 0.18 * side);
	if (r < radius) {
		c = mix(vec3(0.04, 0.03, 0.06), vec3(0.16, 0.12, 0.16), step(0.68, r / radius));
	}
	c = mix(c, ink_color.rgb, 1.0 - smoothstep(0.08 - aa, 0.08 + aa, abs(r - radius)));
	c = mix(c, ink_color.rgb, 1.0 - smoothstep(0.055 - aa, 0.055 + aa, abs(r - (outer - 0.055))));
	if (lid > 0.01) {
		// tapa de madera con una X: el hoyo está cerrado
		float rl = radius * mix(0.2, 1.06, lid);
		if (r < rl) {
			vec3 w = lid_color.rgb * mix(0.85, 1.0, step(0.5, fract(p.x * 1.6 + p.y * 0.3)));
			float xd = min(abs(p.x - p.y), abs(p.x + p.y)) * 0.7071;
			w = mix(w, ink_color.rgb, (1.0 - smoothstep(0.09 - aa, 0.09 + aa, xd)) * step(r, rl * 0.7));
			c = w;
		}
		c = mix(c, ink_color.rgb, (1.0 - smoothstep(0.07 - aa, 0.07 + aa, abs(r - rl))) * step(0.02, lid));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * 0.32;
}
