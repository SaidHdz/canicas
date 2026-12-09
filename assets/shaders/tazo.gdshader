shader_type spatial;
render_mode cull_back, diffuse_toon, specular_toon;
// Tazo estilizado con cel-shading pintado (3 tonos, sombra fría, brillos duros, desgaste a mano).
//
// Cara en capas:  [fondo del material]  ->  [personaje: character_tex RGBA]  ->  [aro de tinta]
// El personaje va centrado en el área de arte (UV 0..1 del círculo). Ver assets/tazos/README.md.

// 0 = Plástico (impreso con brillo), 1 = Metal (lámina impresa), 2 = Peluche (afelpado), 3 = Holográfico (CD)
uniform int material_mode : hint_range(0, 3) = 0;
// 0 = cara, 1 = reverso, 2 = canto/marco
uniform int part : hint_range(0, 2) = 0;
uniform vec4 art_color : source_color = vec4(1.0, 0.8, 0.2, 1.0);   // color principal del Tazo
uniform vec4 art_color2 : source_color = vec4(0.2, 0.5, 1.0, 1.0);  // color de fondo
uniform sampler2D character_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_character = false;
uniform float character_scale : hint_range(0.5, 1.5) = 1.0;
uniform float wear : hint_range(0.0, 1.0) = 0.55;                   // cuánto desgaste pintado
uniform vec4 shadow_color : source_color = vec4(0.42, 0.36, 0.62, 1.0); // sombra fría (morada)

const vec3 INK = vec3(0.05, 0.04, 0.08);

varying vec3 v_obj_normal;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1) * 0.3 + noise(p * 4.3) * 0.15; }

// Arcoíris en escalones (posterizado = look pintado, no degradado realista)
vec3 rainbow_steps(float t) {
	t = floor(fract(t) * 6.0) / 6.0;
	return 0.55 + 0.45 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67)));
}


// Holograma estilo CD: gajos saturados, zonas lavanda, rayos radiales y trama fina
const vec3 CD_COLS[6] = vec3[6](vec3(1.0, 0.28, 0.58), vec3(1.0, 0.56, 0.22), vec3(1.0, 0.90, 0.25),
	vec3(0.04, 0.22, 0.24), vec3(0.18, 0.32, 1.0), vec3(0.62, 0.48, 1.0));
vec3 cd_holo(vec2 uv, float shift) {
	vec2 p = uv - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x) / 6.2831 + 0.5;
	float t = fract(a * 2.0 + shift);
	float k = t * 6.0;
	float i0 = floor(k);
	float blend = smoothstep(0.72, 1.0, fract(k));
	vec3 c = mix(CD_COLS[int(i0) % 6], CD_COLS[int(i0 + 1.0) % 6], blend);
	// grandes zonas lavanda/blancas (el brillo del disco), opuestas entre sí
	float sheen = smoothstep(0.55, 0.95, sin((a * 2.0 - shift * 1.3) * 6.2831) * 0.5 + 0.5);
	c = mix(c, vec3(0.88, 0.84, 1.0), sheen * 0.75);
	// rayos radiales finos claros y oscuros (como pincel de arrastre)
	float n = noise(vec2(a * 160.0, r * 1.5));
	c = mix(c, vec3(1.0, 0.96, 1.0), smoothstep(0.62, 0.9, n) * 0.45);
	c *= 1.0 - smoothstep(0.7, 0.95, noise(vec2(a * 90.0 + 7.0, r))) * 0.35;
	// centro más claro
	c = mix(c, vec3(0.92, 0.9, 1.0), (1.0 - smoothstep(0.0, 0.35, r)) * 0.4);
	// trama fina de impresión
	float dots = step(length(fract(uv * 150.0) - 0.5), 0.28);
	c *= 0.93 + dots * 0.09;
	return c;
}

// ---------------------------------------------------------------- Foil "cosmos" (Holográfico)
// Como las cartas de 2000-2011: figuras sembradas (puntitos, discos, aros, rombos, estrellas) en
// 3 capas con paralaje. Cada figura tiene sus surcos a su propio ángulo y se ilumina COMPLETA con
// un solo color sacado de la ecuación de la rejilla: d(sin θL - sin θV) = nλ, órdenes 1..8,
// d = 1400 nm, color en 12 tonos x 4 pasos con trama ordenada 4x4 fija a la ficha.

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float bayer(vec2 uv) {
	ivec2 q = ivec2(mod(floor(uv * 180.0), 4.0));
	return (BAYER[q.y * 4 + q.x] + 0.5) / 16.0;
}

// longitud de onda (nm) -> color del espectro (ajuste por tramos)
vec3 spectrum(float lam) {
	float t = clamp((lam - 400.0) / 300.0, 0.0, 1.0);
	vec3 c;
	c.r = smoothstep(0.45, 0.62, t) + smoothstep(0.18, 0.0, t) * 0.55;
	c.g = smoothstep(0.12, 0.38, t) * (1.0 - smoothstep(0.62, 0.86, t));
	c.b = 1.0 - smoothstep(0.30, 0.50, t);
	return clamp(c, 0.0, 1.0);
}

// Color de difracción de una figura con surcos en dirección g (todo en espacio de vista).
// Devuelve rgb y en .a cuánta luz agarra.
vec4 grating(vec3 g, vec3 L, vec3 V, float dither) {
	float x = 1400.0 * abs(dot(L, g) - dot(V, g));
	for (int n = 1; n <= 8; n++) {
		float lam = x / float(n);
		if (lam >= 400.0 && lam <= 700.0) {
			// 12 tonos fijos
			float hue = floor((lam - 400.0) / 300.0 * 12.0 + dither * 0.6) / 12.0;
			vec3 c = spectrum(400.0 + (hue + 0.5 / 12.0) * 300.0);
			float strength = 1.0 - float(n - 1) / 8.0;
			return vec4(c, strength);
		}
	}
	return vec4(0.0);
}

// distancia de una figura (negativo = adentro). q en unidades de celda (-0.5..0.5)
float shape_d(int kind, vec2 q, float rad) {
	if (kind == 0) { return length(q) - rad * 0.35; }                 // puntito
	if (kind == 1) { return length(q) - rad; }                        // disco
	if (kind == 2) { return abs(length(q) - rad) - 0.045; }           // aro
	if (kind == 3) { return (abs(q.x) + abs(q.y)) - rad * 1.1; }      // rombo
	float s4 = min(abs(q.x) * 6.0 + abs(q.y), abs(q.y) * 6.0 + abs(q.x)) / 1.4 - rad;
	if (kind == 4) { return s4; }                                     // estrella de 4
	vec2 r = vec2(q.x + q.y, q.y - q.x) * 0.7071;
	float s8 = min(abs(r.x) * 6.0 + abs(r.y), abs(r.y) * 6.0 + abs(r.x)) / 1.4 - rad * 0.7;
	return min(s4, s8);                                               // estrella de 8
}

// Foil completo: película + figuras. lean = inclinación (NORMAL.xy) para el paralaje.
vec3 cosmos(vec2 uv, vec3 N, vec3 V) {
	vec3 L = normalize(vec3(-0.45, 0.55, 1.0));     // una lámpara al frente, arriba a la izquierda
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), N));
	if (length(cross(vec3(0.0, 1.0, 0.0), N)) < 0.05) { t = vec3(1.0, 0.0, 0.0); }
	vec3 b = normalize(cross(N, t));
	float dith = bayer(uv);
	// película entre figuras: plateada-lavanda con un brillo de difracción suave y un reflejo chico
	vec4 film = grating(normalize(t + b * 0.3), L, V, dith);
	vec3 col = mix(vec3(0.70, 0.70, 0.84), film.rgb * 0.75 + 0.25, film.a * 0.35);
	float glare = pow(max(dot(reflect(-L, N), V), 0.0), 60.0);
	col = mix(col, vec3(1.0), step(0.55 + dith * 0.3, glare));
	// 3 capas, cada una se desliza entera con la inclinación (paralaje = profundidad)
	vec2 lean = N.xy;
	for (int layer = 0; layer < 3; layer++) {
		float depth = float(layer) * 0.012;
		float cell = 0.095 + float(layer) * 0.035;
		vec2 p = (uv + lean * depth) / cell;
		vec2 id = floor(p);
		vec2 q = fract(p) - 0.5;
		float h = hash(id + float(layer) * 17.3);
		if (h > 0.55) { continue; }
		int kind = int(floor(hash(id * 1.7 + 3.1 + float(layer)) * 6.0));
		float rad = 0.16 + hash(id + 9.2) * 0.18;
		vec2 jit = (vec2(hash(id + 1.3), hash(id + 5.9)) - 0.5) * (0.9 - rad * 2.0) * 0.5;
		float d = shape_d(kind, q - jit, rad);
		// surcos al ángulo propio de la figura
		float ga = hash(id + 13.7 + float(layer)) * 6.2831;
		vec3 g = t * cos(ga) + b * sin(ga);
		vec4 gc = grating(g, L, V, dith);
		float on = gc.a;
		// estrella de frente a la luz: destello (crece)
		if (kind >= 4 && on > 0.85) {
			d = shape_d(kind, (q - jit) / 1.5, rad);
		}
		if (d < 0.0) {
			// 4 pasos de brillo con trama ordenada
			float lv = floor((0.35 + on * 0.65) * 4.0 + dith) / 4.0;
			// sin luz: apenas más clara que la película (no mugre gris)
			vec3 lit = on > 0.0 ? gc.rgb * lv + vec3(0.12) : col * 1.1 + 0.04;
			if (on > 0.0 && kind != 0 && d > -0.035) { lit *= 0.7; }
			col = lit;
		}
	}
	return col;
}

// Estrella de 4 puntas (destello duro)
float star4(vec2 p, float size) {
	p /= size;
	float cross = max(0.0, 1.0 - abs(p.x) * 9.0 - abs(p.y) * 1.1) + max(0.0, 1.0 - abs(p.y) * 9.0 - abs(p.x) * 1.1);
	float core = max(0.0, 1.0 - length(p) * 3.0);
	return step(0.35, cross + core);
}

// Manchas y raspones pintados (como el concreto/cartón de las referencias)
float grime(vec2 uv) {
	float spots = step(0.74, fbm(uv * 9.0)) * 0.6;
	float specks = step(0.93, hash(floor(uv * 70.0))) * 0.5;
	return clamp(spots + specks, 0.0, 1.0) * wear;
}

vec3 background(vec2 uv, float ndv, float holo_shift) {
	vec2 p = uv - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x);
	float rays = step(0.5, fract(a * 14.0 / 6.2831 + r * 0.25));
	vec3 c1 = art_color2.rgb;
	vec3 c2 = mix(art_color2.rgb, art_color.rgb, 0.35);
	if (material_mode == 0) {
		// PLÁSTICO: impresión plana a dos tonos con estallido (el brillo plástico va encima)
		return mix(c1, c2 * 1.08, rays);
	} else if (material_mode == 1) {
		// METAL: impresión con trama de puntos (halftone) sobre lámina
		vec2 cell = fract(uv * 38.0) - 0.5;
		float dotr = 0.18 + 0.22 * (1.0 - r);
		float halftone = step(length(cell), dotr);
		return mix(c1 * 0.85, c2 * 1.1, max(rays * 0.6, halftone * 0.5));
	} else if (material_mode == 2) {
		// PELUCHE: fondo liso (el afelpado se aplica después)
		return mix(c1, c2, rays * 0.5);
	}
	return cd_holo(uv, holo_shift); // (el holográfico usa cosmos() desde fragment)
}

// Emblema original mientras no haya personaje: canica-mascota con ojos
vec4 placeholder_character(vec2 uv) {
	vec2 p = (uv - 0.5) * 2.0 / character_scale;
	p.y = -p.y;
	float r = length(p);
	float alpha = step(r, 0.58);
	vec3 col = art_color.rgb;
	col = mix(col, min(art_color.rgb * 1.35 + 0.15, vec3(1.0)), step(length(p - vec2(-0.22, 0.26)), 0.13));
	for (int i = 0; i < 2; i++) {
		vec2 e = vec2(i == 0 ? -0.2 : 0.2, 0.02);
		col = mix(col, vec3(1.0), step(length(p - e), 0.13));
		col = mix(col, INK, step(length(p - e - vec2(0.03, -0.02)), 0.06));
	}
	float mouth = step(abs(length(p - vec2(0.0, 0.08)) - 0.28), 0.035) * step(p.y, -0.12);
	col = mix(col, INK, mouth);
	col = mix(col, INK, step(0.52, r));
	return vec4(col, alpha);
}

void vertex() {
	v_obj_normal = NORMAL;
}

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col;
	float emission_amt = 0.0;

	if (part == 0) {
		vec2 uv = UV;
		float r = length(uv - 0.5) * 2.0;
		float holo_shift = NORMAL.x * 0.35 + NORMAL.y * 0.25;
		vec3 bg = material_mode == 3 ? cosmos(uv, NORMAL, VIEW) : background(uv, ndv, holo_shift);
		if (material_mode == 3) {
			emission_amt = 0.12;
		}
		// Capa de personaje (PNG con transparencia) o emblema provisional
		vec4 ch;
		if (has_character) {
			vec2 cuv = (uv - 0.5) / character_scale + 0.5;
			ch = texture(character_tex, cuv);
			ch.a *= step(0.0, cuv.x) * step(cuv.x, 1.0) * step(0.0, cuv.y) * step(cuv.y, 1.0);
		} else {
			ch = placeholder_character(uv);
		}
		// El material también afecta al personaje, sin volverlo irreconocible:
		// las líneas oscuras se respetan y el efecto cae sobre las zonas claras.
		float lum = dot(ch.rgb, vec3(0.3, 0.5, 0.2));
		float light_mask = smoothstep(0.2, 0.75, lum);
		vec3 chc = ch.rgb;
		if (material_mode == 1) {
			vec2 cell = fract(uv * 38.0) - 0.5;
			float ht = step(length(cell), 0.32);
			chc = mix(chc, chc * vec3(1.05, 0.9, 0.68) * (0.88 + ht * 0.2), 0.4);
		}
		col = mix(bg, chc, ch.a);
		if (material_mode == 0) {
			// Brillo plástico: media luna ancha arriba a la izquierda (se mueve un poco con el ángulo)
			vec2 off = NORMAL.xy * 0.06;
			float e1 = smoothstep(0.47, 0.44, length(uv - 0.5));
			float e2 = smoothstep(0.43, 0.46, length(uv - vec2(0.57, 0.6) - off));
			col = mix(col, vec3(1.0), e1 * e2 * 0.38);
			col = mix(col, vec3(1.0), step(length(uv - vec2(0.72, 0.74) - NORMAL.xy * 0.05), 0.035) * 0.7);
		}
		// Reflejo pintado en diagonal (metal): dos franjas duras, como en las referencias
		if (material_mode == 1) {
			float d = (uv.x + uv.y) * 0.7071 + ndv * 0.15;
			float streak = step(abs(d - 0.42), 0.045) + step(abs(d - 0.55), 0.015);
			col = mix(col, vec3(1.0, 0.99, 0.95), clamp(streak, 0.0, 1.0) * 0.55 * step(r, 0.9));
		}
		// Aro de tinta exterior del área de arte
		col = mix(col, INK, step(0.955, r));
	} else if (part == 1) {
		// Reverso impreso simple
		vec2 uv = UV;
		col = mix(vec3(0.90, 0.88, 0.84), art_color.rgb, 0.18);
		col = mix(col, col * 0.85, step(0.5, fract((uv.x + uv.y) * 14.0)));
		col = mix(col, INK, step(abs(length(uv - 0.5) * 2.0 - 0.55), 0.025));
	} else {
		// Canto / marco
		if (material_mode == 0) {
			col = mix(art_color.rgb, vec3(1.0), 0.3);
		} else if (material_mode == 1) {
			col = mix(vec3(0.95, 0.70, 0.25), vec3(0.75, 0.42, 0.20), step(0.5, fract(UV.x * 40.0 + UV.y)));
		} else if (material_mode == 2) {
			col = vec3(0.93, 0.88, 0.78);
		} else {
			// el marco también lleva foil
			col = cosmos(vec2(UV.x * 2.5, UV.y * 0.25), NORMAL, VIEW);
			emission_amt = 0.1;
		}
		// Filo de luz pintado en el bisel superior (look de asset estilizado)
		float bevel = step(0.45, v_obj_normal.y) * step(v_obj_normal.y, 0.93);
		col = mix(col, col * 1.25 + 0.12, bevel * 0.8);
	}

	// PELUCHE: colores pastel, grano de fibra y halo suave en el contorno (las hebras van en tazo_fur)
	if (material_mode == 2 && part != 1) {
		vec2 fuv = part == 0 ? UV : vec2(UV.x * 6.0, UV.y * 0.3);
		col = mix(col, vec3(1.0, 0.97, 0.95), 0.12);
		float fuzz = noise(fuv * 320.0) * 0.6 + noise(fuv * 110.0) * 0.4;
		col *= 0.78 + 0.32 * fuzz;
		col += pow(1.0 - ndv, 1.6) * vec3(0.5, 0.46, 0.42);
	}

	// Desgaste pintado (más en metal, casi nada en holográfico y peluche)
	float wear_mul = material_mode == 1 ? 1.0 : (material_mode == 0 ? 0.6 : 0.3);
	col = mix(col, col * vec3(0.62, 0.55, 0.6), grime(UV * vec2(1.0, part == 2 ? 0.2 : 1.0)) * wear_mul);

	ALBEDO = col;
	EMISSION = col * emission_amt;
	ROUGHNESS = 1.0;
}

void light() {
	// Cel shading de 3 tonos con sombra fría (morada) en vez de negra
	float ndl = dot(NORMAL, LIGHT);
	float soft = material_mode == 2 ? 0.3 : 0.025;
	float b1 = smoothstep(-0.1 - soft, -0.1 + soft, ndl);
	float b2 = smoothstep(0.45 - soft, 0.45 + soft, ndl);
	vec3 shade = mix(shadow_color.rgb * 0.75, vec3(0.86), b1);
	shade = mix(shade, vec3(1.04), b2);
	DIFFUSE_LIGHT += ALBEDO * shade * LIGHT_COLOR * ATTENUATION * 0.32;

	// Brillo duro en forma de mancha (pintado, no reflejo realista).
	// El tamaño sale de los uniforms: SPECULAR_AMOUNT no es fiable en Compatibility.
	float spec_size = 0.0;
	if (part == 2) {
		spec_size = material_mode == 2 ? 0.0 : 0.18;
	} else if (part == 0) {
		// La cara es plana: un brillo de luz la quemaría entera, el reflejo va pintado en fragment()
		spec_size = 0.0;
	}
	if (spec_size > 0.001) {
		vec3 H = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, H), 0.0);
		float spec = smoothstep(1.0 - spec_size * 0.5, 1.0 - spec_size * 0.5 + 0.02, ndh) * b1;
		SPECULAR_LIGHT += LIGHT_COLOR * spec * 0.36 * ATTENUATION;
	}

	// Luz de contorno en escalón
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * b1;
	DIFFUSE_LIGHT += step(0.4, rim) * vec3(1.0, 0.96, 0.9) * 0.12;
}
