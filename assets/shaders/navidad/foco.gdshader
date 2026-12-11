shader_type spatial;
render_mode unshaded;
// Foquito de la serie (PRUEBA): color plano brillante con un puntito blanco; parpadea igual que su brillo.
uniform float blink_speed = 2.2;
varying vec4 v_col;
varying float v_phase;
void vertex() {
	v_col = COLOR;
	v_phase = INSTANCE_CUSTOM.x;
}
void fragment() {
	float on = 0.55 + 0.45 * smoothstep(-0.2, 0.2, sin(TIME * blink_speed + v_phase * 6.28318));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = v_col.rgb * (0.55 + 0.6 * on);
	c = mix(c * 0.55, c, smoothstep(0.15, 0.35, ndv));            // orillita
	c = mix(c, vec3(1.0), smoothstep(0.88, 0.95, ndv) * on * 0.8);  // brillo
	ALBEDO = c;
}
