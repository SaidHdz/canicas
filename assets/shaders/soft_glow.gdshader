shader_type canvas_item;
// Brillo suave detrás de un objeto: resplandor difuminado + rayos muy tenues que giran
// despacio y se desvanecen hacia afuera. Recortado a la ventana redondeada.
uniform vec4 col : source_color = vec4(1.0);
uniform vec2 px_size = vec2(200.0, 150.0);
uniform vec2 center = vec2(0.5, 0.5);
uniform float radius = 12.0;
uniform float strength = 1.0;

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * px_size;
	float inside = 1.0 - smoothstep(-1.0, 1.0, rbox(p, px_size * 0.5, radius));
	vec2 q = (UV - center) * px_size / (min(px_size.x, px_size.y) * 0.5);
	float r = length(q);
	float glow = exp(-r * r * 1.6) * 0.46 + exp(-r * r * 0.5) * 0.12;
	float ang = atan(q.y, q.x) + TIME * 0.12;
	float rays = pow(0.5 + 0.5 * cos(ang * 8.0), 5.0) * smoothstep(0.15, 0.6, r) * exp(-r * 1.3) * 0.16;
	COLOR = vec4(col.rgb, (glow + rays) * inside * strength);
}
