shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Fondo del menú: degradado vertical azul + halo claro arriba. Va en un plano pegado a la cámara.
uniform vec4 top_color : source_color = vec4(0.25, 0.17, 0.30, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.17, 0.11, 0.21, 1.0);
uniform float glow = 0.06;
// Cuadros encima del degradado (se mueven despacito en diagonal)
uniform float square_px = 60.0;
uniform float checker_strength = 0.20;
uniform vec2 scroll = vec2(14.0, 10.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, 1.0 - uv.y));
	float d = length((uv - vec2(0.5, 0.72)) * vec2(1.0, 1.6));
	c += vec3(1.0) * glow * (1.0 - smoothstep(0.0, 0.6, d));
	vec2 p = (FRAGCOORD.xy / VIEWPORT_SIZE.x * 720.0 + scroll * TIME) / square_px;
	vec2 f = fract(p) - 0.5;
	vec2 w = fwidth(p) * 0.75;
	vec2 sgn = smoothstep(-w, w, f) * 2.0 - 1.0;
	float chk = 0.5 - 0.5 * sgn.x * sgn.y;
	c *= 1.0 - checker_strength * chk;
	ALBEDO = c;
}
