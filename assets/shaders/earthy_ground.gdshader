shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Tierra estilo garabato de marca: colores planos a 2 tonos, piedritas y rayitas "//" de plumón,
// pozo con contorno de tinta y lodo húmedo con brillos.

uniform sampler2D grid_tex : source_color, filter_linear_mipmap, repeat_enable;
// Fase actual del rediseño ("mesas rancias"): suelo de prototipo (cuadrícula) mientras se
// dibujan las texturas finales de cada mesa. Apágalo para volver a la tierra de garabatos.
uniform bool prototype_floor = true;
uniform vec4 proto_tint : source_color = vec4(0.80, 0.84, 0.93, 1.0);
uniform float proto_tile = 2.0;
// Fieltro de billar: color plano con rayones sutiles (sin cuadrícula)
uniform bool felt_mode = false;
// Mesa con forma (polígono): fuera del polígono va la banda y luego nada (se ve el fondo)
uniform bool shape_mode = false;
uniform int shape_count = 0;
uniform vec2 shape_poly[48];
uniform float rail_width = 1.0;
uniform vec4 rail_color : source_color = vec4(0.62, 0.52, 0.80, 1.0);
uniform vec4 felt_color : source_color = vec4(0.40, 0.30, 0.55, 1.0);
// Hoyos del billar (modo 1v1): agujeros planos con borde de tinta, hasta 6.
uniform int pocket_count = 0;
uniform vec2 pockets[6];
uniform float pocket_radius = 1.2;
uniform vec4 earth_light : source_color = vec4(0.93, 0.74, 0.50, 1.0);
uniform vec4 earth_mid : source_color = vec4(0.87, 0.67, 0.44, 1.0);
uniform vec4 earth_dark : source_color = vec4(0.78, 0.57, 0.37, 1.0);
uniform vec4 ink_color : source_color = vec4(0.12, 0.07, 0.07, 1.0);
uniform vec4 pit_bottom_color : source_color = vec4(0.30, 0.17, 0.14, 1.0);
uniform vec4 pit_wall_color : source_color = vec4(0.55, 0.34, 0.24, 1.0);
uniform vec4 pit_lip_color : source_color = vec4(0.98, 0.84, 0.62, 1.0);
uniform vec4 mud_color : source_color = vec4(0.42, 0.26, 0.20, 1.0);
uniform vec4 mud_shine : source_color = vec4(0.62, 0.42, 0.34, 1.0);
uniform vec2 pit_center = vec2(0.0, 0.0);
uniform float pit_radius : hint_range(0.5, 4.0) = 1.15;
uniform float pit_depth = 0.52;
uniform vec2 mud_center = vec2(999.0, 999.0);
// Hielo (billar): las canicas casi no frenan encima
uniform vec2 ice_center = vec2(999.0, 999.0);
uniform float ice_radius = 2.0;
uniform float mud_radius = 1.85;
uniform float raya_z = 14.6;

varying vec3 v_local_pos;

float sample_pit_h(vec2 wp) {
	float r = length(wp - pit_center);
	float h = 0.0;
	if (r < pit_radius) {
		float t = r / pit_radius;
		h -= pit_depth * 0.5 * (1.0 + cos(3.14159265 * t));
	}
	float lip = exp(-pow((r - pit_radius * 1.06) / 0.20, 2.0)) * 0.05;
	return h + lip;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p *= 2.15;
		a *= 0.45;
	}
	return v;
}

void vertex() {
	vec2 wp = VERTEX.xz;
	float h = sample_pit_h(wp);
	VERTEX.y = h;
	float eps = 0.08;
	float hx = sample_pit_h(wp + vec2(eps, 0.0));
	float hz = sample_pit_h(wp + vec2(0.0, eps));
	NORMAL = normalize(vec3(h - hx, eps, h - hz));
	v_local_pos = VERTEX;
}

// Distancia a un segmento (para las rayitas de plumón)
float seg_d(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 wp = v_local_pos.xz;
	float r_pit = length(wp - pit_center);
	float aa = fwidth(wp.x) * 1.2;

	// Manchas grandes de tierra con borde duro (2 tonos, sin degradado)
	float macro = fbm(wp * 0.22 + 3.1);
	float patch2 = fbm(wp * 0.55 + 11.7);
	vec3 soil = earth_mid.rgb;
	float am = fwidth(macro) * 1.2;
	float ap = fwidth(patch2) * 1.2;
	soil = mix(soil, earth_dark.rgb, smoothstep(0.50 - am, 0.50 + am, macro));
	soil = mix(soil, earth_light.rgb, smoothstep(0.62 - ap, 0.62 + ap, patch2) * 0.85);

	if (prototype_floor) {
		// Prototipo: cuadros de dos tonos + líneas de cuadrícula (no un color liso)
		vec2 cp = wp / proto_tile;
		vec2 cf = fract(cp) - 0.5;
		vec2 cw = fwidth(cp) * 0.75;
		vec2 cs = smoothstep(-cw, cw, cf) * 2.0 - 1.0;
		float chk = 0.5 - 0.5 * cs.x * cs.y;
		vec3 base = mix(proto_tint.rgb, proto_tint.rgb * 0.86, chk);
		vec3 g = texture(grid_tex, wp / (proto_tile * 0.5)).rgb;
		soil = base * mix(vec3(1.0), g, 0.6);
		if (felt_mode) {
			float n = fbm(wp * 0.18 + 4.0);
			soil = felt_color.rgb * mix(0.94, 1.04, n);
		}
	}
	// Garabatos por celda: piedritas con contorno, rayitas "//" y alguna "x"
	vec2 cell_sz = vec2(1.6);
	vec2 cid = floor(wp / cell_sz);
	vec2 cuv = (wp - cid * cell_sz);
	float rnd = hash21(cid + 7.3);
	float rnd2 = hash21(cid + 19.1);
	vec2 jitter = vec2(hash21(cid + 2.0), hash21(cid + 5.0)) * 0.9 + 0.35;
	if (felt_mode) {
		// rayones del fieltro: rayitas delgadas y escasas, un poco más oscuras
		if (rnd < 0.16) {
			vec2 q = cuv - jitter;
			float ang = rnd2 * 6.283;
			q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * q;
			float d = seg_d(q, vec2(-0.32, 0.0), vec2(0.32, 0.04));
			if (rnd < 0.07) { d = min(d, seg_d(q, vec2(-0.2, 0.12), vec2(0.24, 0.15))); }
			soil = mix(soil, felt_color.rgb * 0.72, 1.0 - smoothstep(0.018 - aa, 0.018 + aa, d));
		}
	} else if (prototype_floor) {
		// sin garabatos en el prototipo
	} else if (rnd < 0.30) {
		// piedrita ovalada
		vec2 q = cuv - jitter;
		float ang = rnd2 * 6.283;
		q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * q;
		float rr = 0.07 + rnd2 * 0.08;
		float d = length(q / vec2(1.0, 0.68)) - rr;
		soil = mix(soil, pit_lip_color.rgb, 1.0 - smoothstep(-aa, aa, d));
		soil = mix(soil, ink_color.rgb, 1.0 - smoothstep(0.022 - aa, 0.022 + aa, abs(d)));
	} else if (rnd < 0.42) {
		// rayitas "//"
		vec2 q = cuv - jitter;
		float d1 = seg_d(q, vec2(-0.10, -0.12), vec2(0.0, 0.12));
		float d2 = seg_d(q, vec2(0.06, -0.12), vec2(0.16, 0.12));
		float d = min(d1, d2);
		soil = mix(soil, earth_dark.rgb * 0.72, 1.0 - smoothstep(0.025 - aa, 0.025 + aa, d));
	} else if (rnd < 0.47) {
		// "x"
		vec2 q = cuv - jitter;
		float d = min(seg_d(q, vec2(-0.09, -0.09), vec2(0.09, 0.09)), seg_d(q, vec2(-0.09, 0.09), vec2(0.09, -0.09)));
		soil = mix(soil, earth_dark.rgb * 0.72, 1.0 - smoothstep(0.022 - aa, 0.022 + aa, d));
	}

	// Hielo: azul claro con vetas blancas y contorno de tinta
	vec2 iq = wp - ice_center;
	float ice_wob = sin(atan(iq.y, iq.x) * 6.0) * 0.10;
	float r_ice = length(iq) + ice_wob;
	if (r_ice < ice_radius + 0.15) {
		float inside_i = 1.0 - smoothstep(ice_radius - aa, ice_radius + aa, r_ice);
		vec3 ice = vec3(0.70, 0.88, 1.0);
		float streak = abs(fract((iq.x + iq.y) * 0.9) - 0.5);
		ice = mix(ice, vec3(0.97, 1.0, 1.0), (1.0 - smoothstep(0.05 - aa, 0.05 + aa, streak)) * 0.8);
		soil = mix(soil, ice, inside_i);
		soil = mix(soil, ink_color.rgb, 1.0 - smoothstep(0.06 - aa, 0.06 + aa, abs(r_ice - ice_radius)));
	}

	// Lodo: chocolate húmedo con brillos, burbujas y contorno de tinta
	float mud_ang = atan(wp.y - mud_center.y, wp.x - mud_center.x);
	float mud_wave = sin(mud_ang * 5.0) * 0.14 + sin(mud_ang * 3.0 + 1.3) * 0.08;
	float r_mud = length(wp - mud_center) + mud_wave;
	if (r_mud < mud_radius + 0.15) {
		float inside = 1.0 - smoothstep(mud_radius - aa, mud_radius + aa, r_mud);
		vec3 mud = mud_color.rgb;
		float wet = fbm(wp * 1.3 + 4.0);
		float aw = fwidth(wet) * 1.2;
		mud = mix(mud, mud_shine.rgb, smoothstep(0.60 - aw, 0.60 + aw, wet));
		// brillos curvos blancos
		vec2 mq = (wp - mud_center) / mud_radius;
		float shine = abs(length(mq - vec2(-0.22, -0.25)) - 0.42);
		float shine_mask = step(0.0, -mq.x - mq.y * 0.2) * step(mq.y, 0.05);
		mud = mix(mud, vec3(0.95, 0.88, 0.82), (1.0 - smoothstep(0.035 - aa, 0.035 + aa, shine)) * shine_mask * 0.85);
		// burbujas
		vec2 bc = floor(wp / 0.7);
		float bh = hash21(bc + 3.3);
		if (bh < 0.25) {
			vec2 bp = wp - (bc + vec2(0.5)) * 0.7;
			float br = 0.06 + bh * 0.2;
			mud = mix(mud, ink_color.rgb, (1.0 - smoothstep(0.018 - aa, 0.018 + aa, abs(length(bp) - br))) * 0.8);
		}
		soil = mix(soil, mud, inside);
		float ring = 1.0 - smoothstep(0.06 - aa, 0.06 + aa, abs(r_mud - mud_radius));
		soil = mix(soil, ink_color.rgb, ring);
	}

	// "LA RAYA": línea de gis discontinua
	float dash = step(0.45, fract(wp.x * 0.9));
	float raya_mask = (1.0 - smoothstep(0.09 - aa, 0.09 + aa, abs(wp.y - raya_z))) * step(abs(wp.x), 6.5) * dash;
	soil = mix(soil, vec3(0.99, 0.96, 0.90), raya_mask);

	// Pozo: bordo claro, contorno de tinta grueso y 3 tonos de profundidad (cel)
	float pit_wob = sin(atan(wp.y - pit_center.y, wp.x - pit_center.x) * 7.0) * 0.03;
	float rp = r_pit + pit_wob;
	float lip = 1.0 - smoothstep(0.22 - aa, 0.22 + aa, abs(rp - pit_radius * 1.08));
	soil = mix(soil, pit_lip_color.rgb, lip * 0.9);
	if (rp < pit_radius) {
		float t = rp / pit_radius;
		vec3 pit_col = pit_wall_color.rgb;
		pit_col = mix(pit_col, mix(pit_wall_color.rgb, pit_bottom_color.rgb, 0.5), step(t, 0.72));
		pit_col = mix(pit_col, pit_bottom_color.rgb, step(t, 0.42));
		soil = pit_col;
	}
	float rim_ink = 1.0 - smoothstep(0.07 - aa, 0.07 + aa, abs(rp - pit_radius));
	soil = mix(soil, ink_color.rgb, rim_ink);

	for (int i = 0; i < 6; i++) {
		if (i >= pocket_count) { break; }
		float rpk = length(wp - pockets[i]);
		float plip = 1.0 - smoothstep(0.16 - aa, 0.16 + aa, abs(rpk - pocket_radius * 1.12));
		soil = mix(soil, felt_mode ? felt_color.rgb * 0.7 : pit_lip_color.rgb, plip * 0.85);
		if (rpk < pocket_radius) {
			float t = rpk / pocket_radius;
			vec3 pc = mix(vec3(0.04, 0.03, 0.06), vec3(0.16, 0.12, 0.16), step(0.68, t));
			soil = pc;
		}
		float pink = 1.0 - smoothstep(0.08 - aa, 0.08 + aa, abs(rpk - pocket_radius));
		soil = mix(soil, ink_color.rgb, pink);
	}

	if (shape_mode && shape_count > 2) {
		bool inside = false;
		float dmin = 1e9;
		for (int i = 0; i < 48; i++) {
			if (i >= shape_count) { break; }
			vec2 a = shape_poly[i];
			vec2 b = shape_poly[(i + 1) % shape_count];
			if (((a.y > wp.y) != (b.y > wp.y)) && (wp.x < (b.x - a.x) * (wp.y - a.y) / (b.y - a.y) + a.x)) {
				inside = !inside;
			}
			dmin = min(dmin, seg_d(wp, a, b));
		}
		float in_pk = 1e9;
		for (int i = 0; i < 6; i++) {
			if (i >= pocket_count) { break; }
			in_pk = min(in_pk, length(wp - pockets[i]) - pocket_radius * 1.2);
		}
		if (inside) {
			// sombrita del borde hacia adentro
			soil *= mix(0.82, 1.0, smoothstep(0.0, 0.35, dmin));
		} else if (in_pk > 0.0) {
			if (dmin > rail_width) { discard; }
			vec3 rc = rail_color.rgb * mix(1.0, 0.86, smoothstep(0.0, rail_width, dmin));
			float edge = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, min(dmin, rail_width - dmin));
			soil = mix(rc, ink_color.rgb, edge);
		}
	}
	ALBEDO = soil;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.05, 0.08, ndotl) * smoothstep(0.35, 0.65, ATTENUATION);
	float shade = mix(0.80, 1.0, band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * shade * 0.32;
}
