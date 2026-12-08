shader_type spatial;
render_mode cull_front, unshaded;

uniform vec4 outline_color : source_color = vec4(0.07, 0.06, 0.11, 1.0);
uniform float outline_width : hint_range(0.0, 0.25) = 0.055;

void vertex() {
	vec3 s = vec3(
		max(length(MODEL_MATRIX[0].xyz), 0.001),
		max(length(MODEL_MATRIX[1].xyz), 0.001),
		max(length(MODEL_MATRIX[2].xyz), 0.001)
	);
	VERTEX += sign(VERTEX) * (outline_width / s);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
