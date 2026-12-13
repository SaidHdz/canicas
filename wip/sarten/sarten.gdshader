shader_type spatial;
// Prueba de estilo (wip): sartén de hierro cel-shading; el fondo de adentro se descarta para que se vea el tapete del juego.
render_mode unshaded, cull_back;

uniform vec3 iron = vec3(0.17, 0.17, 0.21);
uniform vec3 iron_hi = vec3(0.45, 0.47, 0.58);
uniform vec3 wood = vec3(0.50, 0.27, 0.15);
uniform vec3 light_dir = vec3(-0.45, 0.85, 0.35);
uniform bool cut_floor = true;
uniform float floor_y = 0.75;
uniform float handle_z = -9.4;

varying vec3 m_pos;
varying vec3 w_nrm;
varying vec3 m_nrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	m_pos = VERTEX;
	m_nrm = NORMAL;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (cut_floor && m_pos.y < floor_y && m_nrm.y > 0.8 && length(m_pos.xz) < 7.0) {
		discard;
	}
	vec3 n = normalize(w_nrm);
	float l = dot(n, normalize(light_dir));
	float b1 = smoothstep(-0.05, 0.02, l);
	float b2 = smoothstep(0.55, 0.6, l);
	bool is_wood = m_pos.z < handle_z;
	vec3 base = is_wood ? wood : iron;
	if (is_wood) {
		// vetas a lo largo del mango
		float g = sin(m_pos.x * 7.0 + sin(m_pos.z * 0.6) * 1.4 + m_pos.y * 3.0) * 0.5 + 0.5;
		base *= mix(1.0, 0.8, step(0.82, g));
	} else {
		// hierro con motitas (hierro colado) y un poco de óxido rancio en la orilla de arriba
		float sp = hash(floor(m_pos.xz * 6.0) + floor(m_pos.y * 6.0));
		base *= mix(1.0, 0.82, step(0.9, sp));
	}
	vec3 shade = mix(base * 0.55, base, b1);
	shade = mix(shade, is_wood ? base * 1.18 : mix(base, iron_hi, 0.55), b2);
	// brillo cel en el borde de arriba
	float rim_top = smoothstep(0.75, 0.9, n.y) * step(3.6, m_pos.y);
	shade = mix(shade, iron_hi, rim_top * 0.7 * float(!is_wood));
	// tinta por dentro en las orillas que se voltean
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	shade = mix(shade * 0.45, shade, smoothstep(0.1, 0.25, ndv));
	ALBEDO = shade;
}
