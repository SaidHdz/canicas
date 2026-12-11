shader_type spatial;
render_mode cull_back, unshaded;
// Borde negro del pino: igual que toon_outline pero con cull_back (la malla del pino tiene las caras al revés).

uniform vec4 outline_color : source_color = vec4(0.08, 0.07, 0.13, 1.0);
uniform float outline_width : hint_range(0.0, 0.25) = 0.052;
// Mallas de caras planas (corcholata, piedra): empuja desde el centro para no abrir huecos
uniform bool radial = false;
uniform float radial_center_y = 0.0;

void vertex() {
	if (radial) {
		vec3 d = VERTEX - vec3(0.0, radial_center_y, 0.0);
		VERTEX += normalize(d + vec3(0.0001)) * outline_width;
	} else {
		VERTEX += NORMAL * outline_width;
	}
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
