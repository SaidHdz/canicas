shader_type spatial;
render_mode cull_front, unshaded, blend_mix, depth_draw_never;
// Contorno de la bolsa: el casco inflado normal taparía todo lo de adentro (la bolsa es transparente),
// así que solo se pinta la franja donde el casco va de canto (la silueta).

uniform vec4 outline_color : source_color = vec4(0.09, 0.05, 0.11, 1.0);
uniform float outline_width = 0.09;

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = outline_color.rgb;
	ALPHA = 1.0 - smoothstep(0.08, 0.16, facing);
}
