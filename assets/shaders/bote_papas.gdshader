shader_type spatial;
// Bote de papas BotoanaZ (envase): etiqueta pintada que siempre da el frente a la cámara, papel aluminio
// por dentro, orillas de lata y una ventanita abajo para ver las canicas (se recorta: se ve lo de adentro).
render_mode unshaded, cull_back;

uniform sampler2D label : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 light_dir = vec3(-0.45, 0.8, 0.4);
uniform bool window_on = true;
uniform bool is_lid = false;          // la tapa: plástico rojo
uniform float win_half = 0.82;          // medio ancho de la ventana (radianes alrededor)
uniform vec2 win_y = vec2(-8.4, -0.4);  // de dónde a dónde (alto del bote)

varying vec3 m_pos;
varying vec3 m_nrm;
varying vec3 v_cam;     // hacia la cámara, en ejes del bote

const float HALF = 11.485;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	m_pos = VERTEX;
	m_nrm = NORMAL;
	v_cam = normalize(inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[2].xyz);
}

// ángulo alrededor del bote medido desde el lado que ve la cámara
float az_from_front(vec3 p) {
	float a = atan(p.z, p.x) - atan(v_cam.z, v_cam.x);
	return mod(a + PI, TAU) - PI;
}

// ¿dentro de la ventana? (rectángulo redondeado en ángulo × alto)
float win_sdf(float az, float y) {
	float r = 0.9;
	vec2 c = vec2(0.0, (win_y.x + win_y.y) * 0.5);
	vec2 h = vec2(win_half * 3.22, (win_y.y - win_y.x) * 0.5);
	vec2 q = abs(vec2(az * 3.22, y) - c) - h + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(wn, normalize(light_dir));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float r = length(m_pos.xz);
	float az = az_from_front(m_pos);
	vec3 c;
	bool outer = r > 3.1 && abs(m_nrm.y) < 0.5;
	bool lip = r > 3.28 || abs(m_pos.y) > 10.85;
	if (is_lid) {
		vec3 red = vec3(0.86, 0.22, 0.22);
		c = mix(red * 0.6, red, smoothstep(-0.2, 0.4, l));
		c = mix(c, vec3(1.0, 0.75, 0.7), smoothstep(0.75, 0.95, l) * 0.35);
		float ring = smoothstep(0.08, 0.0, abs(r - 2.6)) * step(0.5, abs(m_nrm.y));
		c = mix(c, red * 0.55, ring);
	} else if (outer && !lip) {
		float d = win_sdf(az, m_pos.y);
		if (window_on && d < 0.0) {
			discard;
		}
		vec2 uv = vec2(0.5 - az / TAU, 1.0 - (m_pos.y + HALF) / (2.0 * HALF));
		c = texture(label, uv).rgb;
		// marco de la ventana: tinta y orillita crema
		if (window_on) {
			c = mix(vec3(0.96, 0.92, 0.86), c, smoothstep(0.18, 0.26, d));
			c = mix(vec3(0.12, 0.06, 0.08), c, smoothstep(0.05, 0.12, d));
		}
		// sombreado pintado del cilindro + brillo de cartón plastificado
		c *= mix(0.62, 1.0, smoothstep(0.05, 0.55, ndv)) * mix(0.85, 1.0, smoothstep(-0.2, 0.3, l));
		float gl = exp(-pow((az + 0.55) * 4.0, 2.0));
		c = mix(c, vec3(1.0), gl * 0.22);
	} else if (r < 3.05 && abs(m_nrm.y) < 0.5) {
		// papel aluminio de adentro, con arruguitas
		vec2 fp = vec2(atan(m_pos.z, m_pos.x) * 4.0, m_pos.y * 1.3);
		vec2 fi = floor(fp); vec2 ff = fract(fp); ff = ff * ff * (3.0 - 2.0 * ff);
		float wr = mix(mix(hash(fi), hash(fi + vec2(1, 0)), ff.x), mix(hash(fi + vec2(0, 1)), hash(fi + vec2(1, 1)), ff.x), ff.y);
		c = mix(vec3(0.50, 0.51, 0.58), vec3(0.78, 0.79, 0.85), wr * 0.7 + 0.15);
		c *= mix(0.7, 1.0, smoothstep(-0.3, 0.6, l));
	} else {
		// orillas de lata y fondo: plateado pintado
		c = mix(vec3(0.42, 0.43, 0.50), vec3(0.82, 0.83, 0.90), smoothstep(-0.2, 0.7, l));
		c = mix(c, vec3(0.95, 0.95, 1.0), smoothstep(0.88, 0.96, ndv) * 0.25);
	}
	ALBEDO = c;
}
