shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// KABOOM de caricatura en la mesa (Bomba de Tiempo / la moneda que revienta): cartel que ve a la cámara.
#include "res://assets/shaders/vfx/vfx_kaboom.gdshaderinc"

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float px = fwidth(p.x);
	vec4 c = kaboom(p, progress, px);
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb;
}
