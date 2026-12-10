shader_type canvas_item;
// KABOOM de caricatura (versión 2D, para pruebas y HUD)
#include "res://assets/shaders/vfx/vfx_kaboom.gdshaderinc"

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float px = fwidth(p.x);
	COLOR = kaboom(p, progress, px);
}
