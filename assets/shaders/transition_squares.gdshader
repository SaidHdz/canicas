shader_type canvas_item;
// Transición entre pantallas: los mismos cuadros del fondo del menú (ui_backdrop) van apareciendo
// uno por uno en diagonal, de la esquina de abajo a la derecha a la de arriba a la izquierda, y al
// destaparse se van en el mismo orden.
// phase: 0..1 tapa la pantalla, 1..2 la destapa.
uniform vec4 top_color : source_color = vec4(0.25, 0.17, 0.30, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.17, 0.11, 0.21, 1.0);
uniform float square_px = 112.0;
uniform float contrast = 0.22;
uniform vec2 scroll = vec2(16.0, 16.0);
uniform vec2 size_px = vec2(720.0, 1280.0);
uniform float phase = 0.0;
uniform float spread = 0.32;   // cuánto se encima la animación de un cuadro con la del siguiente

float rbox(vec2 p, float h, float r) {
	vec2 q = abs(p) - vec2(h - r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	float s = 720.0 / size_px.x;
	vec2 sh = scroll * TIME;
	vec2 px = UV * size_px * s + sh;
	vec2 cell = floor(px / square_px);
	vec2 f = fract(px / square_px) - 0.5;
	// orden de aparición: según dónde está el centro del cuadro en la pantalla
	vec2 cuv = ((cell + 0.5) * square_px - sh) / (size_px * s);
	float t = clamp(((1.0 - cuv.x) + (1.0 - cuv.y)) * 0.5, 0.0, 1.0);
	float w = 1.0 - spread;
	float a_in = clamp((phase - t * w) / spread, 0.0, 1.0);
	float a_out = clamp((phase - 1.0 - t * w) / spread, 0.0, 1.0);
	float a = a_in * (1.0 - a_out);
	// crece con rebotito (pasa un poco de su tamaño y regresa)
	float e = 1.0 - pow(1.0 - a, 3.0);
	float half_s = a >= 0.999 ? 0.52 : 0.5 * e * (1.0 + 0.12 * sin(a * 3.14159));
	float rad = 0.16 * (1.0 - a);
	float d = rbox(f, half_s, rad);
	float aa = 1.5 / square_px;
	float mask = 1.0 - smoothstep(-aa, aa, d);

	// el mismo dibujo del fondo del menú (cuadros con silueta de canica)
	vec3 c = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, UV.y));
	bool odd = mod(cell.x + cell.y, 2.0) > 0.5;
	vec3 dark = c * (1.0 - contrast);
	vec3 base = odd ? dark : c;
	vec3 other = odd ? c : dark;
	float flip = mod(cell.y, 2.0) > 0.5 ? -1.0 : 1.0;
	vec2 q = vec2(f.x * flip, -f.y);
	float r = 0.27;
	float body = 1.0 - smoothstep(r - aa, r + aa, length(q));
	float hl = 1.0 - smoothstep(0.065 - aa, 0.065 + aa, length(q - vec2(-0.09, 0.10)));
	float ang = atan(q.y, q.x) * 2.0 + length(q) * 14.0;
	float swirl = (1.0 - smoothstep(0.10, 0.16, abs(sin(ang)))) * step(length(q), r - 0.05) * step(0.09, length(q));
	float mark = clamp(body - hl - swirl * 0.6, 0.0, 1.0);
	float shd = (1.0 - smoothstep(r - aa, r + aa, length(q - vec2(0.035, -0.035)))) * (1.0 - body);
	vec3 col = mix(base, other, mark);
	col = mix(col, base * 0.82, shd * 0.6);
	// orillita oscura mientras el cuadro todavía está creciendo
	float rim = (1.0 - smoothstep(-0.05, -0.02, d)) ;
	col = mix(col * 0.55, col, a >= 0.999 ? 1.0 : rim);
	COLOR = vec4(col, mask);
}
