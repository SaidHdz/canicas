shader_type spatial;
// Contorno del bote de papas: solo por fuera (la pared de adentro no lleva, si no tapa la ventanita).
render_mode cull_front, unshaded;

uniform vec4 outline_color : source_color = vec4(0.09, 0.05, 0.11, 1.0);
uniform float outline_width = 0.07;
uniform float inner_r = 3.05;
varying float keep;

void vertex() {
	float r = length(VERTEX.xz);
	keep = (r < inner_r && VERTEX.y < 11.4) ? 0.0 : 1.0;
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	if (keep < 0.5) { discard; }
	ALBEDO = outline_color.rgb;
}
