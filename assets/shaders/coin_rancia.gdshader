shader_type spatial;
render_mode cull_disabled, unshaded;
// Moneda rancia del volado: latón percudido, verdín, rayones y una foto estampada en cada cara.
// COLOR.r del vértice: 0 = cara de arriba, 1 = cara de abajo, 0.5 = canto.

uniform sampler2D face_a : source_color, filter_nearest;
uniform sampler2D face_b : source_color, filter_nearest;
uniform float seed = 0.0;

varying float v_part;
varying vec3 v_local;

const vec3 INK = vec3(0.07, 0.05, 0.04);
const vec3 BRASS_D = vec3(0.45, 0.31, 0.13);
const vec3 BRASS_M = vec3(0.74, 0.56, 0.24);
const vec3 BRASS_L = vec3(0.96, 0.82, 0.46);
const vec3 PATINA = vec3(0.36, 0.52, 0.40);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	v_part = COLOR.r;
	v_local = VERTEX;
}

vec3 brass(float t) {
	t = clamp(t, 0.0, 1.0);
	return t < 0.5 ? mix(BRASS_D, BRASS_M, step(0.25, t)) : mix(BRASS_M, BRASS_L, step(0.78, t));
}

void fragment() {
	vec2 uv = UV;
	vec3 col;
	float tone = 0.55;
	float photo = 0.0;
	if (v_part < 0.25 || v_part > 0.75) {
		vec2 p = uv - 0.5;
		float r = length(p) * 2.0;
		// aro levantado y fila de puntitos alrededor
		float rim = step(0.80, r);
		float beads = step(0.70, r) * step(r, 0.78) * step(length(fract(vec2(atan(p.y, p.x) * 36.0 / 6.2831, 0.5)) - 0.5), 0.32);
		// foto estampada en sepia, posterizada
		vec2 fuv = p / 0.62 + 0.5;
		vec3 ph = v_part < 0.25 ? texture(face_a, fuv).rgb : texture(face_b, fuv).rgb;
		float lum = dot(ph, vec3(0.3, 0.55, 0.15));
		float inside = step(r, 0.62);
		lum = clamp((lum - 0.5) * 1.35 + 0.5, 0.0, 1.0);
		tone = mix(0.45, lum, inside);
		tone = mix(tone, 0.8, rim);
		tone = mix(tone, 0.9, beads);
		col = brass(tone);
		// la foto: sepia de latón con algo de su color, para que se reconozca el meme
		vec3 sep = mix(BRASS_D * 0.6, BRASS_L * 1.05, floor(lum * 5.0) / 4.0);
		col = mix(col, mix(sep, ph, 0.45), inside);
		photo = inside;
		// marco de tinta alrededor de la foto y en la orilla
		col = mix(col, INK, step(abs(r - 0.64), 0.025));
		col = mix(col, INK * 1.6, step(abs(r - 0.80), 0.012));
	} else {
		// canto con estrías (como moneda de verdad) y orillas más oscuras
		float st = step(0.5, fract(uv.x * 160.0));
		col = brass(0.3 + st * 0.45);
		col = mix(col, INK, step(abs(uv.y - 0.5), 0.5) * step(0.42, abs(uv.y - 0.5)) * 0.8);
	}
	// verdín en manchas y mugre
	float pat = noise(v_local.xz * 2.2 + seed * 13.0) * 0.6 + noise(v_local.xz * 6.0 - seed * 7.0) * 0.4;
	float grime_k = 1.0 - photo * 0.8;
	col = mix(col, PATINA, step(0.66, pat) * 0.75 * grime_k);
	col = mix(col, col * 0.62, step(0.58, noise(v_local.xz * 4.0 + 3.1 + seed)) * 0.5 * grime_k);
	// rayones claros
	vec2 q = v_local.xz * 1.3 + seed;
	float sc = min(abs(q.x * 0.6 + q.y - 0.4 + sin(q.x * 3.0) * 0.05), abs(q.x - q.y * 0.3 + 0.7));
	col = mix(col, BRASS_L, step(sc, 0.018) * 0.8);
	// trama de impresión
	vec2 g = fract(FRAGCOORD.xy / 5.0) - 0.5;
	col *= 0.95 + 0.07 * step(length(g), 0.25);
	// luz propia en dos tonos (la escena del billar no tiene luces)
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (!FRONT_FACING) { n = -n; }
	float lit = dot(n, normalize(vec3(-0.4, 1.0, -0.5)));
	col *= mix(0.62, 1.08, step(0.35, lit));
	ALBEDO = col;
}
