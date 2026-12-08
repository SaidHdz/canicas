shader_type spatial;
render_mode cull_front, unshaded;

uniform vec4 outline_color : source_color = vec4(0.08, 0.07, 0.13, 1.0);
uniform float outline_width : hint_range(0.0, 0.25) = 0.052;

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
