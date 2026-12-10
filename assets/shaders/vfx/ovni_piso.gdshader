shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Mancha de luz del rayo del ovni en el piso (plano horizontal: se ve en perspectiva, como óvalo).
uniform float k : hint_range(0.0, 1.0) = 1.0;
uniform vec3 col : source_color = vec3(0.6, 1.0, 0.78);

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float fill = 0.32 * (1.0 - smoothstep(0.55, 0.95, d));
	float ring = 0.45 * smoothstep(0.8, 0.88, d) * (1.0 - smoothstep(0.9, 0.98, d));
	ALBEDO = mix(col, vec3(0.95, 1.0, 0.95), ring / 0.45 * 0.6);
	ALPHA = clamp((fill + ring) * k, 0.0, 1.0);
}
