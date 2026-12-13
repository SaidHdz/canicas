shader_type spatial;
// Prueba (wip): fondo de la sartén pintado (hierro con aceite y burbujitas), en lugar del fieltro.
render_mode unshaded, cull_disabled;

// colores en sRGB
uniform vec3 base_col = vec3(0.25, 0.25, 0.31);
uniform vec3 deep_col = vec3(0.17, 0.17, 0.22);
uniform vec3 oil_col = vec3(0.78, 0.56, 0.20);
uniform vec3 shine_col = vec3(0.70, 0.70, 0.80);
uniform float radius = 9.45;
varying vec2 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { wp = VERTEX.xz; }

void fragment() {
	float r = length(wp) / radius;
	vec3 c = mix(base_col, deep_col, smoothstep(0.55, 1.0, r));
	c *= mix(0.92, 1.06, noise(wp * 0.35));
	// charcos de aceite ámbar transparentes
	float on_ = noise(wp * 0.42 + 3.1);
	float oil = smoothstep(0.66, 0.7, on_);
	c = mix(c, mix(c, oil_col, 0.18), oil);
	float oil_edge = smoothstep(0.64, 0.66, on_) - smoothstep(0.66, 0.68, on_);
	c = mix(c, oil_col * 0.9, oil_edge * 0.45);
	// brillo suave del aceite (reflejo pintado)
	float sh = smoothstep(0.62, 0.7, noise(wp * 0.16 + vec2(9.0, 2.0))) * smoothstep(0.9, 0.3, r);
	c = mix(c, shine_col, sh * 0.18);
	// burbujitas de aceite
	vec2 cell = floor(wp * 1.4);
	vec2 cp = (cell + vec2(hash(cell), hash(cell + 3.7)) * 0.8 + 0.1) / 1.4;
	float bs = 0.035 + hash(cell + 9.1) * 0.06;
	float d = length(wp - cp);
	float on = step(hash(cell + 5.5), 0.22 * (0.4 + oil));
	float ring = (1.0 - smoothstep(bs - 0.02, bs, d)) * on;
	c = mix(c, oil_col * 1.15, ring * 0.85);
	c = mix(c, vec3(1.0, 0.95, 0.8), (1.0 - smoothstep(0.0, bs * 0.45, length(wp - cp - vec2(-bs * 0.3, -bs * 0.3)))) * on * 0.9);
	ALBEDO = c;
}
