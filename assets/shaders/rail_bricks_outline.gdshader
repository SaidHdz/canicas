shader_type spatial;
render_mode cull_front, unshaded;
#include "res://assets/shaders/rail_bricks_inc.gdshaderinc"
uniform vec4 outline_color : source_color = vec4(0.07, 0.06, 0.11, 1.0);
uniform float outline_width = 0.06;

void vertex() {
	VERTEX = rail_displace(VERTEX, UV, UV2, COLOR, TIME) + NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
