shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Brillo de los foquitos (PRUEBA): cuadro que siempre mira a la cámara y se pinta con puntitos de semitono
// (como la luz del rayo del ovni del gif): puntos grandes en el centro que se hacen chiquitos hacia afuera.
// MultiMesh: COLOR = color del foco, INSTANCE_CUSTOM.x = fase del parpadeo.
uniform float dot_px = 7.0;        // tamaño de la rejilla de puntitos en pantalla
uniform float intensity = 1.0;
uniform float blink_speed = 2.2;
uniform bool billboard = true;   // apagado: charco de luz acostado en el piso

varying vec4 v_col;
varying float v_phase;

void vertex() {
	if (billboard) {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
	}
	v_col = COLOR;
	v_phase = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// parpadeo en cadena: cada foco tiene su fase
	float on = 0.55 + 0.45 * smoothstep(-0.2, 0.2, sin(TIME * blink_speed + v_phase * 6.28318));
	float fall = clamp(1.0 - r, 0.0, 1.0);
	// semitono en pantalla
	vec2 g = FRAGCOORD.xy / dot_px;
	vec2 c = fract(g) - 0.5;
	float rad = 0.62 * pow(fall, 1.4) * on;
	float dots = 1.0 - smoothstep(rad - 0.08, rad + 0.02, length(c));
	float core = smoothstep(0.32, 0.0, r) * on;
	vec3 col = v_col.rgb * (dots * 0.9 + core * 1.4) * intensity;
	ALBEDO = col;
}
