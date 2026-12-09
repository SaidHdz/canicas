shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Fondo del menú: cuadros grandes que se deslizan en diagonal (como el de Wiener Crossing);
// cada cuadro lleva la silueta de una canica pintada con el color del otro cuadro.
uniform vec4 top_color : source_color = vec4(0.25, 0.17, 0.30, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.17, 0.11, 0.21, 1.0);
uniform float glow = 0.06;
uniform float square_px = 112.0;
uniform float contrast = 0.22;     // qué tan distinto es un cuadro del otro
uniform vec2 scroll = vec2(16.0, 16.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, 1.0 - uv.y));
	float d = length((uv - vec2(0.5, 0.72)) * vec2(1.0, 1.6));
	c += vec3(1.0) * glow * (1.0 - smoothstep(0.0, 0.6, d));

	vec2 px = FRAGCOORD.xy / VIEWPORT_SIZE.x * 720.0 + scroll * TIME;
	vec2 cell = floor(px / square_px);
	vec2 f = fract(px / square_px) - 0.5;          // -0.5..0.5 dentro del cuadro
	bool odd = mod(cell.x + cell.y, 2.0) > 0.5;
	vec3 dark = c * (1.0 - contrast);
	vec3 base = odd ? dark : c;
	vec3 other = odd ? c : dark;

	// en filas alternas la canica va girada, para que no se vea tan de rejilla
	float flip = mod(cell.y, 2.0) > 0.5 ? -1.0 : 1.0;
	vec2 q = f * vec2(flip, 1.0);
	float aa = 1.5 / square_px;
	float r = 0.27;
	float body = 1.0 - smoothstep(r - aa, r + aa, length(q));
	// brillito (hueco) y remolino de vidrio adentro
	float hl = 1.0 - smoothstep(0.065 - aa, 0.065 + aa, length(q - vec2(-0.09, 0.10)));
	float ang = atan(q.y, q.x) * 2.0 + length(q) * 14.0;
	float swirl = (1.0 - smoothstep(0.10, 0.16, abs(sin(ang)))) * step(length(q), r - 0.05) * step(0.09, length(q));
	float mark = clamp(body - hl - swirl * 0.6, 0.0, 1.0);
	// sombrita abajo a la derecha
	float sh = (1.0 - smoothstep(r - aa, r + aa, length(q - vec2(0.035, -0.035)))) * (1.0 - body);
	vec3 col = mix(base, other, mark);
	col = mix(col, base * 0.82, sh * 0.6);
	ALBEDO = col;
}
