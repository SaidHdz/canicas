shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Rayo del ovni gato: cono de luz que se desvanece hacia abajo; las orillas brillan un poco más.
// Va dentro de la misma vista 3D del gato, así tiene su mismo ángulo.
uniform float k : hint_range(0.0, 1.0) = 1.0;
uniform vec3 top_col : source_color = vec3(0.88, 1.0, 0.9);
uniform vec3 bot_col : source_color = vec3(0.45, 1.0, 0.72);

void fragment() {
	float y = clamp(UV.y, 0.0, 1.0);          // 0 junto al ovni, 1 en el piso
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float a = mix(0.5, 0.12, y) * (0.55 + 0.6 * rim * rim);
	ALBEDO = mix(top_col, bot_col, y);
	ALPHA = clamp(a * k, 0.0, 1.0);
}
