shader_type spatial;
render_mode unshaded, cull_back;
// Cabeza de PELONCHAS (jefe de la Racha Maldita, personaje del usuario): pelón blanco, ojeras
// oscuras con rayitas onduladas, párpados caídos, nariz de una línea y boquita chueca.
// La cara está en el +Z local (el nodo voltea el +Z hacia la cámara). Con is_ear pinta una oreja
// con su puntada en X.

uniform vec3 skin = vec3(0.97, 0.97, 0.98);
uniform vec3 skin_dark = vec3(0.78, 0.80, 0.88);
uniform vec3 bag = vec3(0.20, 0.20, 0.30);
uniform vec3 ink = vec3(0.06, 0.05, 0.12);
uniform float hurt = 0.0;     // 1 = ojos en X (le pegaron)
uniform float angry = 0.0;    // 1 = cejas enojadas y párpados en V
uniform float blink = 0.0;    // 1 = ojos cerrados
uniform float flash = 0.0;    // destello blanco al recibir daño
uniform vec2 look = vec2(0.0);
uniform bool is_ear = false;
// la cara es el dibujo del usuario (refe recortada y pasada a blanco); lo de arriba queda de respaldo
uniform sampler2D face_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = true;
varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

float line_mask(float d, float w) {
	return 1.0 - smoothstep(w, w + 0.012, d);
}

vec3 eye(vec2 p, vec2 c, float side, vec3 col) {
	vec2 q = p - c;
	float r = 0.35;
	float d = length(q * vec2(1.0, 1.08));
	float inside = 1.0 - smoothstep(r - 0.006, r + 0.006, d);
	// párpado: línea caída (más baja hacia afuera); enojado = en V hacia el centro
	float tilt = mix(-0.12 * side, 0.30 * side, angry);
	float lid_y = mix(0.02, -0.07, angry) + q.x * tilt;
	lid_y = mix(lid_y, -0.30, blink);
	float below = step(q.y, lid_y);
	vec3 e = bag;
	// rayitas onduladas en la ojera (como la refe)
	float wave = abs(fract((q.x + sin(q.y * 26.0) * 0.022) * 9.0) - 0.5);
	e = mix(e, ink, (1.0 - smoothstep(0.05, 0.11, wave)) * 0.8 * step(lid_y + 0.03, q.y));
	// lo blanco del ojo
	vec3 white = vec3(0.86, 0.88, 0.95);
	e = mix(e, white, below);
	// pupila chiquita y cansada
	vec2 pp = q - vec2(look.x * 0.09, -0.14 + look.y * 0.05);
	float pup = 1.0 - smoothstep(0.105, 0.118, length(pp * vec2(1.0, 0.88)));
	e = mix(e, ink, pup * below * (1.0 - hurt));
	e = mix(e, vec3(1.0), (1.0 - smoothstep(0.026, 0.036, length(pp - vec2(-0.035, 0.04)))) * below * (1.0 - hurt));
	// línea del párpado y pestañitas de abajo
	e = mix(e, ink, line_mask(abs(q.y - lid_y), 0.016));
	e = mix(e, ink, line_mask(abs(length(q * vec2(1.0, 1.08)) - (r - 0.07)), 0.009) * step(q.y, -0.2) * 0.6);
	// ojos en X cuando le pegan
	float x1 = seg(q, vec2(-0.19, -0.19), vec2(0.19, 0.19));
	float x2 = seg(q, vec2(-0.19, 0.19), vec2(0.19, -0.19));
	e = mix(e, mix(bag, white, 0.0), hurt * inside);
	e = mix(e, white, line_mask(min(x1, x2), 0.045) * hurt);
	// contorno
	vec3 o = mix(col, e, inside);
	o = mix(o, ink, line_mask(abs(d - r), 0.02));
	return o;
}

void fragment() {
	vec3 o = normalize(v_obj);
	vec3 n = normalize(NORMAL);
	// toon de 2 tonos: luz de arriba a la izquierda (lado izquierdo en sombra azul, como la refe)
	float lam = dot(n, normalize(vec3(0.55, 0.5, 0.65)));
	vec3 col = lam > 0.05 ? skin : skin_dark;
	col = mix(col, vec3(1.0), smoothstep(0.82, 0.86, lam) * 0.5);
	if (is_ear) {
		vec2 p = o.xy;
		float x1 = seg(p, vec2(-0.25, -0.25), vec2(0.25, 0.25));
		float x2 = seg(p, vec2(-0.25, 0.25), vec2(0.25, -0.25));
		col = mix(col, ink, line_mask(min(x1, x2), 0.05) * step(0.0, o.z));
	} else if (o.z > 0.0 && use_tex) {
		vec2 p = o.xy;
		vec3 t = texture(face_tex, vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5)).rgb;
		float lum = dot(t, vec3(0.333));
		// sombra del lado izquierdo (como la refe) sobre lo claro; las líneas se quedan negras
		col = t * (lam > 0.05 ? 1.0 : 0.86);
		// enojado: se pone rojito
		col = mix(col, col * vec3(1.0, 0.72, 0.72), angry * 0.55 * smoothstep(0.5, 0.9, lum));
		// le pegan: ojos en X encima
		for (int i = 0; i < 2; i++) {
			vec2 ec = i == 0 ? vec2(-0.54, -0.24) : vec2(0.46, -0.21);
			vec2 q = p - ec;
			float inside = 1.0 - smoothstep(0.30, 0.31, length(q));
			float x1 = seg(q, vec2(-0.17, -0.17), vec2(0.17, 0.17));
			float x2 = seg(q, vec2(-0.17, 0.17), vec2(0.17, -0.17));
			col = mix(col, vec3(0.95), inside * hurt);
			col = mix(col, ink, line_mask(abs(length(q) - 0.30), 0.02) * hurt);
			col = mix(col, ink, line_mask(min(x1, x2), 0.04) * hurt);
		}
	} else if (o.z > 0.0) {
		vec2 p = o.xy;   // decal plano
		col = eye(p, vec2(-0.395, 0.08), -1.0, col);
		col = eye(p, vec2(0.395, 0.08), 1.0, col);
		// cejas: ovalitos (enojado: se inclinan)
		for (int i = 0; i < 2; i++) {
			float s = i == 0 ? -1.0 : 1.0;
			vec2 bc = vec2(0.36 * s, 0.6 - angry * 0.05);
			vec2 bq = p - bc;
			float ang = angry * 0.5 * s;
			bq = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * bq;
			float br = length(bq * vec2(1.0, 2.4));
			col = mix(col, ink, 1.0 - smoothstep(0.075, 0.085, br));
			col = mix(col, ink, line_mask(abs(br - 0.08), 0.012));
		}
		// nariz: una línea larga que baja entre los ojos y un ganchito
		col = mix(col, ink, line_mask(seg(p, vec2(-0.02, 0.22), vec2(0.0, -0.36)), 0.013));
		col = mix(col, ink, line_mask(seg(p, vec2(0.0, -0.36), vec2(0.07, -0.39)), 0.013));
		// boquita chueca (enojado: más abierta)
		float mh = angry * 0.05;
		col = mix(col, ink, line_mask(seg(p, vec2(-0.13, -0.55 + mh * 0.3), vec2(0.06, -0.54)), 0.014));
		if (angry > 0.5) {
			float mo = length((p - vec2(-0.03, -0.6)) * vec2(1.0, 1.6));
			col = mix(col, ink, 1.0 - smoothstep(0.07, 0.08, mo));
			col = mix(col, vec3(0.85, 0.35, 0.45), 1.0 - smoothstep(0.03, 0.04, length(p - vec2(-0.03, -0.63))));
		}
	}
	col = mix(col, vec3(1.0), flash);
	ALBEDO = col;
}
