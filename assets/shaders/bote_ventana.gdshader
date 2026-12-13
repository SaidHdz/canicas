shader_type spatial;
// Plástico de la ventanita del bote de papas (encima de las canicas): tantito brillo y reflejo.
render_mode unshaded, cull_back, blend_mix, depth_draw_never;

uniform float win_half = 0.82;
uniform vec2 win_y = vec2(-8.4, -0.4);
varying vec3 m_pos;
varying vec3 v_cam;

void vertex() {
	m_pos = VERTEX;
	v_cam = normalize(inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[2].xyz);
}

void fragment() {
	float r = length(m_pos.xz);
	if (r < 3.1 || r > 3.28 || abs(m_pos.y) > 10.85) { discard; }
	float az = mod(atan(m_pos.z, m_pos.x) - atan(v_cam.z, v_cam.x) + PI, TAU) - PI;
	float rr = 0.9;
	vec2 c = vec2(0.0, (win_y.x + win_y.y) * 0.5);
	vec2 h = vec2(win_half * 3.22, (win_y.y - win_y.x) * 0.5);
	vec2 q = abs(vec2(az * 3.22, m_pos.y) - c) - h + rr;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rr;
	if (d > 0.0) { discard; }
	// reflejo diagonal pintado
	float s = fract((az * 3.22 + m_pos.y * 0.55) * 0.18);
	float streak = smoothstep(0.0, 0.04, s) * (1.0 - smoothstep(0.1, 0.16, s));
	ALBEDO = vec3(1.0);
	ALPHA = 0.08 + streak * 0.35 + (1.0 - smoothstep(0.0, 0.5, -d)) * 0.15;
}
