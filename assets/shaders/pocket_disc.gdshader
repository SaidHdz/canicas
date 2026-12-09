shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_opaque;
// Hoyo de la mesa (un cuadrito por hoyo, en MultiMesh). INSTANCE_CUSTOM.r = tapa (0 abierto, 1 cerrado).
uniform vec4 lip_color : source_color = vec4(0.28, 0.21, 0.38, 1.0);
uniform vec4 ink_color : source_color = vec4(0.12, 0.07, 0.07, 1.0);
uniform vec4 lid_color : source_color = vec4(0.86, 0.62, 0.30, 1.0);
uniform float radius = 1.1;
uniform float half_size = 1.6;
varying float lid;

void vertex() {
	lid = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	float aa = fwidth(r) * 1.2;
	if (r > radius * 1.12 + 0.17) { discard; }
	vec3 c = lip_color.rgb;
	if (r < radius) {
		c = mix(vec3(0.04, 0.03, 0.06), vec3(0.16, 0.12, 0.16), step(0.68, r / radius));
	}
	c = mix(c, ink_color.rgb, 1.0 - smoothstep(0.08 - aa, 0.08 + aa, abs(r - radius)));
	if (lid > 0.01) {
		// tapa de madera con una X: el hoyo está cerrado
		float rl = radius * mix(0.2, 1.06, lid);
		if (r < rl) {
			vec3 w = lid_color.rgb * mix(0.85, 1.0, step(0.5, fract(p.x * 1.6 + p.y * 0.3)));
			float xd = min(abs(p.x - p.y), abs(p.x + p.y)) * 0.7071;
			w = mix(w, ink_color.rgb, (1.0 - smoothstep(0.09 - aa, 0.09 + aa, xd)) * step(r, rl * 0.7));
			c = w;
		}
		c = mix(c, ink_color.rgb, (1.0 - smoothstep(0.07 - aa, 0.07 + aa, abs(r - rl))) * step(0.02, lid));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * 0.32;
}
