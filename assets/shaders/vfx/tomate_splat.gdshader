shader_type canvas_item;
// Embarrado del tomatazo. Todo es una "distancia a la orilla" (SDF) que junta varias manchas con mínimo
// suave (se ven pegajosas): la mancha grande, manchas medianas, gotitas alrededor unidas por chorritos que
// salen del centro, y escurridos que van bajando despacio con su gota en la punta. Encima: orilla de tinta,
// sombra hacia la orilla, pulpa clara, semillitas y un brillo de caricatura (como si fuera un domo mojado).

uniform float t = 0.0;            // segundos desde el golpe
uniform float fade = 1.0;
uniform vec2 rect_size = vec2(340.0, 460.0);
uniform vec2 center = vec2(170.0, 170.0);
uniform vec4 blobs[12];           // xy centro (px), z radio, w retraso (s)
uniform int n_blobs = 0;
uniform vec4 drips[6];            // x, y de arranque, z ancho, w largo final
uniform int n_drips = 0;
uniform float seed = 0.0;
uniform vec4 red : source_color = vec4(0.90, 0.14, 0.10, 1.0);
uniform vec4 red_dark : source_color = vec4(0.52, 0.04, 0.07, 1.0);
uniform vec4 pulp : source_color = vec4(1.0, 0.45, 0.32, 1.0);
uniform vec4 ink : source_color = vec4(0.07, 0.04, 0.10, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}
// cápsula que se adelgaza de ra (en a) a rb (en b)
float sd_cap(vec2 p, vec2 a, vec2 b, float ra, float rb) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.001), 0.0, 1.0);
	return length(pa - ba * h) - mix(ra, rb, h);
}
// sale con rebotito (ease out back)
float grow(float x) {
	x = clamp(x, 0.0, 1.0) - 1.0;
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x;
}

float scene(vec2 p) {
	float d = 1e5;
	float main_r = n_blobs > 0 ? blobs[0].z : 40.0;
	for (int i = 0; i < 12; i++) {
		if (i >= n_blobs) break;
		vec4 b = blobs[i];
		float k = grow((t - b.w) / 0.13);
		if (k <= 0.002) continue;
		vec2 c = b.xy * mix(0.35, 1.0, clamp((t - b.w) / 0.1, 0.0, 1.0));
		vec2 q = p - c;
		// la orilla tiembla tantito al principio (gelatina) y se queda quieta
		float wob = 1.0 + 0.07 * sin(atan(q.y, q.x) * 7.0 + seed * 6.0 + t * 16.0) * exp(-t * 4.0);
		float di = length(q) - b.z * k * wob;
		if (i > 0) {
			// chorrito que une la gota con el centro (más delgado entre más lejos)
			di = smin(di, sd_cap(p, vec2(0.0), c, main_r * 0.32 * k, b.z * 0.4 * k), 7.0);
		}
		d = smin(d, di, 12.0);
	}
	// escurridos: bajan despacio y se van frenando
	for (int j = 0; j < 6; j++) {
		if (j >= n_drips) break;
		vec4 q = drips[j];
		float L = q.w * (1.0 - exp(-max(t - 0.18, 0.0) * 0.8));
		vec2 a = vec2(q.x, q.y);
		vec2 e = a + vec2(sin(seed + float(j)) * 3.0, L);
		float dd = sd_cap(p, a, e, q.z, q.z * 0.7);
		dd = min(dd, length(p - e - vec2(0.0, q.z * 0.25)) - q.z * (1.05 + 0.1 * sin(t * 3.0 + float(j))));
		d = smin(d, dd, 9.0);
	}
	// orilla irregular
	d += (noise(p * 0.07 + seed * 13.0) - 0.5) * 6.0;
	return d;
}

void fragment() {
	vec2 p = UV * rect_size - center;
	float d = scene(p);
	if (d > 5.0) {
		COLOR = vec4(0.0);
	} else {
		float inner = clamp(-d / 34.0, 0.0, 1.0);
		vec3 col = mix(red_dark.rgb, red.rgb, smoothstep(0.0, 0.3, inner));
		// pulpa más clara en manchones
		float n = noise(p * 0.09 + seed * 7.0);
		col = mix(col, pulp.rgb, smoothstep(0.6, 0.72, n) * smoothstep(0.15, 0.6, inner) * 0.75);
		// semillitas
		vec2 cell = floor(p / 15.0);
		vec2 fr = fract(p / 15.0) - 0.5;
		vec2 off = (vec2(hash(cell + 1.3), hash(cell + 7.1)) - 0.5) * 0.45;
		float rot = hash(cell + 3.7) * 6.28;
		vec2 sp = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * (fr - off);
		float seed_m = step(0.74, hash(cell + seed)) * (1.0 - smoothstep(0.1, 0.14, length(sp * vec2(1.0, 1.8))));
		col = mix(col, vec3(1.0, 0.86, 0.46), seed_m * smoothstep(10.0, 18.0, -d));
		// volumen: la mancha es como un domo mojado (normal sacada de la altura)
		float hgt = sqrt(clamp(-d / 26.0, 0.0, 1.0));
		vec2 g = vec2(dFdx(hgt), dFdy(hgt));
		vec3 nrm = normalize(vec3(-g * 14.0, 1.0));
		vec3 L = normalize(vec3(-0.55, -0.75, 0.75));
		float dif = dot(nrm, L);
		col *= mix(0.74, 1.06, smoothstep(0.25, 0.55, dif));
		float spec = pow(max(dot(reflect(-L, nrm), vec3(0.0, 0.0, 1.0)), 0.0), 18.0);
		col = mix(col, vec3(1.0, 0.96, 0.92), step(0.5, spec) * 0.9);
		// orilla de tinta
		float body = smoothstep(0.6, -0.6, d);
		col = mix(ink.rgb, col, body);
		float a = smoothstep(5.0, 3.8, d);
		COLOR = vec4(col, a * fade);
	}
}
