shader_type spatial;
// Prueba (wip): sartén "pintada a mano" con las caras planas del modelo (como la referencia del usuario).
render_mode unshaded, cull_back;

// colores tal cual se ven (Compatibility no convierte en unshaded)
uniform vec3 iron_dark = vec3(0.15, 0.14, 0.19);
uniform vec3 iron = vec3(0.27, 0.27, 0.33);
uniform vec3 iron_light = vec3(0.42, 0.42, 0.51);
uniform vec3 edge_light = vec3(0.52, 0.52, 0.60);
uniform vec3 floor_col = vec3(0.17, 0.17, 0.22);
uniform vec3 cloth = vec3(0.66, 0.62, 0.52);
uniform vec3 light_dir = vec3(-0.5, 0.8, 0.45);
uniform bool cut_floor = true;
uniform float handle_z = -9.4;

varying vec3 m_pos;
varying vec3 w_pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	m_pos = VERTEX;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// normal de cara plana (como la referencia): sale de las derivadas, no de la malla
	vec3 vn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(vn, VIEW) < 0.0) { vn = -vn; }
	vec3 wn0 = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	vec3 fn = normalize(inverse(mat3(MODEL_MATRIX)) * wn0);
	if (cut_floor && m_pos.y < 0.6 && fn.y > 0.9 && length(m_pos.xz) < 8.1) {
		discard;
	}
	vec3 wn = wn0;
	float l = dot(wn, normalize(light_dir));
	// pincelada: ruido grande que mueve la luz, como pintura
	float ang = atan(m_pos.z, m_pos.x);
	float brush = noise(vec2(ang * 3.0, m_pos.y * 0.8) + m_pos.xz * 0.15) * 0.65 + noise(m_pos.xz * 1.3 + m_pos.y * 0.9) * 0.35;
	float t = clamp(l * 0.7 + 0.25 + (brush - 0.5) * 0.28, 0.0, 1.0);
	vec3 c = mix(iron_dark, iron, smoothstep(0.1, 0.5, t));
	c = mix(c, iron_light, smoothstep(0.62, 0.9, t));
	// más claro arriba (la orilla agarra luz), más oscuro abajo
	c *= mix(0.78, 1.08, smoothstep(-0.5, 4.0, m_pos.y));
	bool handle = m_pos.z < handle_z;
	if (handle) {
		// cinta de tela enrollada en el mango
		float band = step(-12.3, m_pos.z) * step(m_pos.z, -10.6);
		if (band > 0.5) {
			float wrap = step(0.5, fract((m_pos.z + m_pos.x * 0.35) * 2.2));
			c = cloth * mix(0.8, 1.0, wrap) * mix(0.7, 1.05, smoothstep(0.0, 0.8, t));
		}
	}
	// orilla de arriba: tira clara (agarra la luz) y filo de las paredes de afuera que se aclara hacia arriba
	float top_rim = step(0.75, fn.y) * step(2.9, m_pos.y);
	c = mix(c, edge_light, top_rim * mix(0.55, 0.85, brush));
	float side = 1.0 - abs(fn.y);
	c = mix(c, iron_light, side * smoothstep(3.2, 4.1, m_pos.y) * 0.6 * float(length(m_pos.xz) > 8.6));
	// paredes de adentro más oscuras, con la luz pintada en la parte de arriba
	float inner = step(length(m_pos.xz), 8.3) * step(0.75, m_pos.y) * step(m_pos.y, 2.95) * side;
	c = mix(c, mix(iron_dark, iron, smoothstep(0.8, 2.9, m_pos.y) * clamp(t + 0.2, 0.0, 1.0)), inner * 0.8);
	// grasa vieja abajo por fuera
	c = mix(c, iron_dark * 0.8, smoothstep(1.0, -0.5, m_pos.y) * 0.5 * float(length(m_pos.xz) > 8.6));
	// rayones finitos
	float scr = step(0.985, noise(vec2(m_pos.x * 14.0 + m_pos.z * 3.0, m_pos.y * 2.0 + m_pos.z * 14.0)));
	c = mix(c, iron_light, scr * 0.35);
	// BRILLOS EN LAS ARISTAS (como la referencia): filos claros donde se juntan las caras, más fuertes del lado de la luz
	float rr_ = length(m_pos.xz);
	float lit_side = clamp(dot(normalize(vec3(m_pos.x, 0.0, m_pos.z) * mat3(MODEL_MATRIX) + vec3(0.0, 0.6, 0.0)), normalize(light_dir)) * 0.8 + 0.5, 0.15, 1.0);
	float hl = 0.0;
	if (!handle) {
		float seg = radians(30.0);
		float da = abs(ang - round(ang / seg) * seg) * rr_;              // distancia a la arista vertical más cercana
		float on_wall = (1.0 - abs(fn.y)) * step(0.0, m_pos.y + 0.6);
		float up = smoothstep(0.4, 3.0, m_pos.y);
		hl = max(hl, (1.0 - smoothstep(0.0, 0.75, da)) * on_wall * up * up * 0.5);
		// filo de arriba, por fuera y por dentro
		float top_d = abs(m_pos.y - 3.01);
		hl = max(hl, (1.0 - smoothstep(0.0, 0.45, top_d)) * smoothstep(8.6, 9.0, rr_) * 0.7);
		hl = max(hl, (1.0 - smoothstep(0.0, 0.4, top_d)) * (1.0 - smoothstep(7.7, 8.0, rr_)) * 0.5);
	}
	// cualquier otra arista (mango, orilla del hoyo del mango): la detecta el cambio de normal
	hl = max(hl, smoothstep(0.1, 0.5, length(fwidth(fn))) * 0.4 * float(handle));
	// motitas de brillo pintadas a lo largo del filo
	float dab = mix(0.75, 1.0, noise(m_pos.xz * 2.5 + m_pos.y * 3.0));
	float k = clamp(hl * lit_side * dab, 0.0, 1.0);
	c = mix(c, mix(c, vec3(0.74, 0.75, 0.83), 0.75), k * k * (3.0 - 2.0 * k) * 0.8);
	// fondo (cuando no se corta): oscuro como la orilla del fondo pintado
	if (m_pos.y < 0.6 && fn.y > 0.9 && length(m_pos.xz) < 8.1) { c = floor_col; }
	ALBEDO = c;
}
