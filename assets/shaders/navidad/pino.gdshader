shader_type spatial;
render_mode cull_disabled;
// Pino de la mesa NAVIDAD. Misma luz que las cosas del juego (toon_object.gdshader): 3 tonos de luz,
// orilla oscura de tinta y brillito de borde. Colores: hojas verdes, nieve escurrida arriba de cada
// piso, parte de abajo de los pisos más oscura y tronco café con vetas. El borde negro va aparte.
// El modelo (scripts/billiard/Pino.gd) manda en COLOR: r = altura dentro del piso (0 orilla, 1 punta),
// g = vuelta alrededor (0..1), b = parte (0 hojas, 0.5 parte de abajo del piso, 1 tronco), a = piso.

uniform vec4 leaf_color : source_color = vec4(0.30, 0.62, 0.30, 1.0);
uniform vec4 under_color : source_color = vec4(0.14, 0.36, 0.26, 1.0);
uniform vec4 trunk_color : source_color = vec4(0.55, 0.34, 0.20, 1.0);
uniform vec4 snow_color : source_color = vec4(0.88, 0.92, 0.98, 1.0);
uniform float snow_line = 0.20;      // desde qué altura del piso empieza la nieve
uniform float snow_drip = 0.20;      // qué tanto escurre
// igual que _make_box_toon_material (Arena.gd)
uniform float shadow_tint = 0.66;
uniform float rim_strength = 0.14;
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float ink_rim_darkness = 0.22;

void fragment() {
	float t = COLOR.r;
	float ang = COLOR.g;
	float part = COLOR.b;
	float tier = COLOR.a * 4.0;
	vec3 col;
	if (part > 0.75) {
		// tronco con vetas
		float veta = step(0.55, fract(ang * 9.0 + sin(t * 6.0) * 0.15));
		col = mix(trunk_color.rgb, trunk_color.rgb * 0.82, veta);
	} else if (part > 0.25) {
		col = under_color.rgb;
	} else {
		// borde de la nieve: ondulado (escurridos) y distinto en cada piso
		float a = ang * 6.28318;
		float edge = snow_line + snow_drip * abs(sin(a * 3.0 + tier * 1.7)) + 0.05 * sin(a * 11.0 + tier);
		float aa = fwidth(t) * 1.2;
		float snow = smoothstep(edge - aa, edge + aa, t);
		col = mix(leaf_color.rgb, snow_color.rgb, snow);
	}
	// orilla oscura de tinta (como toon_object)
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	col = mix(col * (1.0 - ink_rim_darkness), col, smoothstep(0.14, 0.26, ndotv));
	ALBEDO = col;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band1 = smoothstep(-0.08, -0.02, ndotl);
	float band2 = smoothstep(0.38, 0.44, ndotl);
	float shade = mix(shadow_tint, 0.82, band1);
	shade = mix(shade, 0.98, band2);
	vec3 lit = ALBEDO * LIGHT_COLOR * ATTENUATION * shade * 0.30;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(0.0, 0.2, ndotl);
	lit += rim_color.rgb * step(0.38, rim) * rim_strength * 0.18;
	DIFFUSE_LIGHT += lit;
}
