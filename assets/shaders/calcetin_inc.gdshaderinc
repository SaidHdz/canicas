// Calcetín (envase): lo comparten el cuerpo, la pelusa, la tinta y los bultos.
// Bultos: las canicas de adentro se pintan con la misma tela (lump = true) y lo que sobresale
// del calcetín parece la tela estirada encima de cada canica.
uniform vec4 bumps[8];                 // xyz = centro de cada canica (modelo), w = 1 si está
uniform float bump_r = 1.35;
uniform vec4 main_color : source_color = vec4(0.84, 0.16, 0.2, 1.0);
uniform vec4 accent_color : source_color = vec4(0.98, 0.93, 0.82, 1.0);
uniform bool lump = false;             // true en las canicas: m_pos se pasa al espacio del calcetín
uniform mat4 sock_inv;                 // mundo -> modelo del calcetín (solo para lump)
uniform vec3 light_dir = vec3(-0.45, 0.8, 0.55);   // luz fija en espacio de vista

varying vec3 m_pos;      // posición en el modelo del calcetín (para colores y textura)

vec3 c_model_pos(vec3 v, mat4 model) {
	if (lump) {
		return (sock_inv * (model * vec4(v, 1.0))).xyz;
	}
	return v;
}

float c_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float c_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(c_hash(i), c_hash(i + vec3(1, 0, 0)), f.x),
			mix(c_hash(i + vec3(0, 1, 0)), c_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(c_hash(i + vec3(0, 0, 1)), c_hash(i + vec3(1, 0, 1)), f.x),
			mix(c_hash(i + vec3(0, 1, 1)), c_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Borde de arriba del calcetín (la boca va inclinada en el modelo)
float c_top_y(float x) {
	return 10.38 + (x - 2.5) * (8.93 - 10.38) / (10.5 - 2.5);
}

// Color de la tela: puño, talón y punta en color de acento; resorte en el puño.
vec3 c_cloth(vec3 p) {
	float below_top = c_top_y(p.x) - p.y;
	float cuff = 1.0 - smoothstep(2.0, 2.15, below_top);
	float heel = 1.0 - smoothstep(2.3, 2.45, length(p.xy - vec2(6.2, -6.0)));
	float toe = smoothstep(6.0, 6.15, -p.x);
	float acc = max(cuff, max(heel, toe));
	vec3 col = mix(main_color.rgb, accent_color.rgb, acc);
	// resorte del puño: rayitas a lo largo de la pierna
	vec2 along = normalize(vec2(8.0, -1.45));
	float rib = smoothstep(0.35, 0.5, abs(fract(dot(p.xy, along) * 1.7) - 0.5) * 2.0);
	col *= 1.0 - cuff * rib * 0.12;
	// costura entre puño y pierna
	col *= 1.0 - 0.28 * (1.0 - smoothstep(0.0, 0.09, abs(below_top - 2.07)));
	return col;
}

// Tela afelpada con toon de 3 tonos, grano, motitas y brillo de pelusa de canto.
vec3 c_felt(vec3 p, vec3 n, vec3 view) {
	vec3 col = c_cloth(p);
	float grain = c_noise(p * 7.0) * 0.6 + c_noise(p * 19.0) * 0.4;
	col *= 0.9 + grain * 0.18;
	float fleck = step(0.93, c_hash(floor(p * 22.0)));
	col = mix(col, col * 1.25 + 0.05, fleck * 0.5);
	float ndl = dot(n, normalize(light_dir));
	float b1 = smoothstep(-0.05, 0.02, ndl);
	float b2 = smoothstep(0.42, 0.48, ndl);
	float shade = mix(0.6, 0.86, b1);
	shade = mix(shade, 1.0, b2);
	vec3 c = col * shade;
	float ndv = clamp(dot(n, view), 0.0, 1.0);
	float sheen = pow(1.0 - ndv, 2.2) * (0.55 + 0.45 * c_noise(p * 14.0));
	c += (col * 0.6 + 0.12) * sheen * 0.55;
	c = mix(c * 0.55, c, smoothstep(0.08, 0.2, ndv));
	return c;
}
