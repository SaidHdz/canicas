shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled;
// Vidrio de refresco estilo cómic: transparente al centro, orilla de tinta, franjas de brillo
// duras y trama de puntos en la sombra. `inner` = pasada de las caras de atrás (más tenue).

uniform vec4 tint : source_color = vec4(0.55, 0.86, 0.72, 1.0);
uniform vec4 ink : source_color = vec4(0.09, 0.05, 0.11, 1.0);
uniform float body_alpha = 0.10;
uniform bool inner = false;
uniform float dot_px = 5.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = abs(dot(n, normalize(VIEW)));
	float fres = 1.0 - facing;
	vec3 col = tint.rgb;
	float a = body_alpha + pow(fres, 1.6) * 0.55;
	if (inner) {
		col = tint.rgb * 0.55;
		a = body_alpha * 0.9 + pow(fres, 2.0) * 0.25;
	} else {
		// sombra con trama en el lado lejos de la luz
		float lam = dot(n, normalize(vec3(-0.5, 0.7, 0.5)));
		vec2 g = fract(FRAGCOORD.xy / dot_px) - 0.5;
		float band = clamp((0.2 - lam) / 0.6, 0.0, 1.0);
		float ht = 1.0 - smoothstep(band * 0.55 - 0.08, band * 0.55 + 0.08, length(g));
		col = mix(col, col * 0.55, ht * step(0.05, band));
		a += ht * step(0.05, band) * 0.18;
		// franjas de brillo verticales (en espacio de vista)
		float s1 = 1.0 - smoothstep(0.05, 0.09, abs(n.x + 0.42));
		float s2 = 1.0 - smoothstep(0.015, 0.035, abs(n.x + 0.18));
		float hl = max(s1, s2 * 0.8) * step(0.0, n.z);
		col = mix(col, vec3(1.0), hl);
		a = max(a, hl * 0.95);
		// orilla de tinta
		float rim = smoothstep(0.78, 0.9, fres);
		col = mix(col, ink.rgb, rim);
		a = max(a, rim * 0.95);
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
