shader_type canvas_item;
render_mode blend_add;
// Efecto de la carta según rareza: 0 nada, 1 metal (brillo que cruza), 2 holográfico (arcoíris),
// 3 épico (destellos + pulso). Se suma encima del arte, recortado a la ventana redondeada.
uniform int mode = 0;
uniform vec2 px_size = vec2(140.0, 120.0);
uniform float radius = 10.0;
uniform float seed = 0.0;

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * px_size;
	float inside = step(rbox(p, px_size * 0.5, radius), 0.0);
	float t = TIME + seed * 7.3;
	vec3 col = vec3(0.0);
	if (mode == 1) {
		float x = UV.x + UV.y * 0.7;
		float ph = fract(t * 0.3) * 3.4 - 1.0;
		float band = smoothstep(0.16, 0.0, abs(x - ph));
		col = vec3(0.95, 0.97, 1.0) * band * 0.55;
	} else if (mode == 2) {
		float x = UV.x * 1.1 + UV.y * 0.9 + t * 0.22;
		vec3 rb = 0.5 + 0.5 * cos(6.2831 * (x * 1.4 + vec3(0.0, 0.33, 0.67)));
		float sweep = 0.5 + 0.5 * sin((UV.x - UV.y) * 8.0 - t * 2.2);
		col = rb * (0.10 + 0.24 * sweep * sweep);
	} else if (mode == 3) {
		vec2 cells = vec2(7.0, 6.0);
		vec2 g = floor(UV * cells);
		float h = fract(sin(dot(g + seed, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 f = fract(UV * cells) - 0.5;
		float tw = pow(max(0.0, sin(t * 2.6 + h * 25.0)), 10.0);
		float star = (smoothstep(0.06, 0.0, abs(f.x)) * smoothstep(0.35, 0.0, abs(f.y))
			+ smoothstep(0.06, 0.0, abs(f.y)) * smoothstep(0.35, 0.0, abs(f.x))) * tw * step(0.55, h);
		col = vec3(1.0, 0.9, 1.0) * star * 0.9 + vec3(0.6, 0.3, 1.0) * (0.06 + 0.05 * sin(t * 2.0));
	}
	COLOR = vec4(col * inside, 1.0);
}
