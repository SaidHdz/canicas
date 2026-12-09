shader_type spatial;
render_mode cull_front, unshaded;
uniform vec4 outline_color : source_color = vec4(0.07, 0.06, 0.11, 1.0);
uniform float outline_width = 0.055;

void vertex() {
	float b = sin(TIME * 2.4 + INSTANCE_CUSTOM.r * 6.283) * 0.045;
	VERTEX.y = (VERTEX.y + 0.5) * (1.0 + b) - 0.5;
	vec3 s = vec3(max(length(MODEL_MATRIX[0].xyz), 0.001), max(length(MODEL_MATRIX[1].xyz), 0.001), max(length(MODEL_MATRIX[2].xyz), 0.001));
	VERTEX += sign(VERTEX) * (outline_width / s);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
