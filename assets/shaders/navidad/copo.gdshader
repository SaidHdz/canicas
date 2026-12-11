shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Copo de nieve (PRUEBA): bolita blanca suave con orilla azulita; siempre mira a la cámara.
// Se usa con CPUParticles3D (billboard de partículas).
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = 1.0 - smoothstep(0.55, 0.75, r);
	ALBEDO = mix(vec3(1.0), vec3(0.80, 0.88, 1.0), smoothstep(0.2, 0.6, r));
	ALPHA = a * COLOR.a;
}
