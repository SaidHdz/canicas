shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Fondo del menú: degradado vertical azul + halo claro arriba. Va en un plano pegado a la cámara.
uniform vec4 top_color : source_color = vec4(0.29, 0.36, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.16, 0.60, 1.0, 1.0);
uniform float glow = 0.28;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, 1.0 - uv.y));
	float d = length((uv - vec2(0.5, 0.72)) * vec2(1.0, 1.6));
	c += vec3(1.0) * glow * (1.0 - smoothstep(0.0, 0.6, d));
	ALBEDO = c;
}
