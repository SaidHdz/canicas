shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled;
// Bolsa ziploc estilo cómic: plástico casi transparente con arrugas de brillo, cierre de color con
// sus rayitas y recuadro blanco de "NOMBRE:" con CANICAS a plumón. `inner` = caras de atrás.
// Coordenadas de bolsa_ziploc.obj: cierre en y 8.87..10.71, la pestaña de arriba hasta 13.3.

uniform sampler2D label : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.86, 0.94, 1.0, 1.0);
uniform vec4 zip_col : source_color = vec4(0.93, 0.25, 0.27, 1.0);
uniform vec4 ink : source_color = vec4(0.09, 0.05, 0.11, 1.0);
uniform bool inner = false;
uniform float front_sign = 1.0;   // +1 si la cara +Z del modelo ve a la cámara, -1 si no
uniform vec2 zip_y = vec2(8.87, 10.71);
uniform vec4 label_box = vec4(-5.0, 3.0, 5.0, 6.9);   // x0, y0, x1, y1

varying vec3 m_pos;
varying vec3 m_nrm;

void vertex() {
	m_pos = VERTEX;
	m_nrm = NORMAL;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = abs(dot(n, normalize(VIEW)));
	float fres = 1.0 - facing;
	// solo la cara de afuera de la bolsa: la pared de adentro (el grosor del plástico) se pintaba encima
	// en desorden y se veía el cierre de atrás cruzando la etiqueta
	bool outer = dot(m_nrm.xz, m_pos.xz) > 0.0 || abs(m_nrm.y) > 0.7;
	// dentro de una misma malla el orden de los triángulos es al azar: la mitad de atrás la pinta la
	// pasada `inner` (que va antes) y la de adelante esta, así nada de atrás queda encima de la etiqueta
	float zf = m_pos.z * front_sign;
	if (!outer || (inner && zf > 0.3) || (!inner && zf < -0.3)) {
		discard;
	}
	vec3 col = tint.rgb;
	float a = 0.11 + pow(fres, 1.5) * 0.4;
	bool zip = m_pos.y > zip_y.x && m_pos.y < zip_y.y;
	bool flap = m_pos.y >= zip_y.y;
	if (zip) {
		// cierre: franja de color con rayitas más oscuras
		float r = fract((m_pos.y - zip_y.x) / ((zip_y.y - zip_y.x) / 3.0));
		col = mix(zip_col.rgb, zip_col.rgb * 0.62, smoothstep(0.35, 0.5, r) * (1.0 - smoothstep(0.75, 0.9, r)));
		a = inner ? 0.55 : 0.92;
	} else if (flap) {
		// pestaña de arriba: plástico más grueso, un poco lechoso
		col = mix(tint.rgb, vec3(1.0), 0.35);
		a = (inner ? 0.12 : 0.2) + pow(fres, 1.5) * 0.4;
	}
	if (inner) {
		col *= 0.7;
		a *= 0.7;
	} else if (!zip) {
		// arrugas: vetas de brillo diagonales que siguen el plástico
		vec2 q = vec2(m_pos.x * 0.3 + m_pos.y * 0.22, m_pos.y * 0.45 - m_pos.x * 0.12);
		float w = vnoise(q + vec2(3.1, 7.7)) * 0.8 + vnoise(q * 2.1) * 0.2;
		float crease = 1.0 - smoothstep(0.0, 0.018, abs(w - 0.62));
		float hl = crease * smoothstep(0.3, 0.6, vnoise(q * 1.3 + 11.0));
		col = mix(col, vec3(1.0), hl * 0.85);
		a = max(a, hl * 0.6);
		// franja de brillo grande, vertical en vista
		float s1 = 1.0 - smoothstep(0.06, 0.11, abs(n.x + 0.38));
		col = mix(col, vec3(1.0), s1 * 0.8);
		a = max(a, s1 * 0.6);
		// recuadro de NOMBRE (solo por fuera y en las caras anchas)
		if (abs(m_nrm.z) > 0.55 && !flap) {
			float u = (m_pos.x - label_box.x) / (label_box.z - label_box.x);
			if (m_nrm.z < 0.0) u = 1.0 - u;
			float v = 1.0 - (m_pos.y - label_box.y) / (label_box.w - label_box.y);
			if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
				vec4 lt = texture(label, vec2(u, v));
				col = mix(col, lt.rgb, lt.a);
				a = max(a, lt.a * 0.97);
			}
		}
		// orilla de tinta
		float rim = smoothstep(0.86, 0.95, fres);
		col = mix(col, ink.rgb, rim);
		a = max(a, rim * 0.9);
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
