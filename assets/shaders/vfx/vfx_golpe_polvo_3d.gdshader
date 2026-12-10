shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// GOLPE CON POLVO en 3D: cuadro que siempre mira a la cámara, a la altura del choque.
// Las canicas quedan delante (prueba de profundidad), así el polvo nunca las tapa.
#include "res://assets/shaders/vfx/vfx_golpe_polvo.gdshaderinc"

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec4 c = golpe_color(p, progress, fwidth(p.x) * 2.2);
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb;
}
