shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Fieltro de la mesa (malla real con la forma de la mesa: sin cálculos de polígono por pixel).
// COLOR.r = sombrita del borde (la pone la malla).
uniform vec4 felt_color : source_color = vec4(0.40, 0.30, 0.55, 1.0);
varying vec2 wp;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float seg_d(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void vertex() {
	wp = VERTEX.xz;
}

void fragment() {
	float aa = fwidth(wp.x) * 1.2;
	vec3 c = felt_color.rgb * mix(0.94, 1.04, vnoise(wp * 0.18 + 4.0));
	vec2 cid = floor(wp / 1.6);
	float rnd = hash21(cid + 7.3);
	if (rnd < 0.16) {
		float rnd2 = hash21(cid + 19.1);
		vec2 jitter = vec2(hash21(cid + 2.0), hash21(cid + 5.0)) * 0.9 + 0.35;
		vec2 q = wp - cid * 1.6 - jitter;
		float ang = rnd2 * 6.283;
		q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * q;
		float d = seg_d(q, vec2(-0.32, 0.0), vec2(0.32, 0.04));
		c = mix(c, felt_color.rgb * 0.72, 1.0 - smoothstep(0.018 - aa, 0.018 + aa, d));
	}
	ALBEDO = c * COLOR.r;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.05, 0.08, ndotl) * smoothstep(0.35, 0.65, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * mix(0.80, 1.0, band) * 0.32;
}
