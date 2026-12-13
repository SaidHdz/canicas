shader_type spatial;
render_mode unshaded, cull_back;
// Ojo de bulto de la skin OJOTES: esfera blanca con iris y pupila que miran para todos lados
// (a saltitos, cada ojo a su ritmo) y parpadean. Su +Z local apunta hacia afuera de la canica.

uniform vec4 iris_color : source_color = vec4(0.3, 0.7, 0.4, 1.0);
uniform vec4 lid_color : source_color = vec4(0.85, 0.5, 0.6, 1.0);
uniform float seed = 0.0;
varying vec3 v_obj;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	vec3 o = normalize(v_obj);
	vec3 ink = vec3(0.07, 0.05, 0.11);
	float ph = TIME * 0.55 + seed * 0.37;
	float k0 = floor(ph);
	vec2 g0 = vec2(h(vec2(k0, seed)) - 0.5, h(vec2(seed, k0 + 7.0)) - 0.5);
	vec2 g1 = vec2(h(vec2(k0 + 1.0, seed)) - 0.5, h(vec2(seed, k0 + 8.0)) - 0.5);
	vec2 g = mix(g0, g1, smoothstep(0.85, 1.0, fract(ph))) * 0.7;
	vec3 look = normalize(vec3(g, 1.0));
	float a = acos(clamp(dot(o, look), -1.0, 1.0));      // ángulo desde el centro de la mirada
	vec3 c = mix(vec3(1.0, 0.95, 0.9), vec3(0.88, 0.8, 0.78), smoothstep(-0.2, -0.8, o.y));
	float ir = 0.62;
	vec3 irc = mix(iris_color.rgb * 0.6, mix(iris_color.rgb, vec3(1.0, 0.9, 0.4), 0.25), smoothstep(ir, 0.0, a));
	c = mix(c, irc, 1.0 - smoothstep(ir - 0.02, ir + 0.02, a));
	c = mix(c, ink, 1.0 - smoothstep(0.03, 0.06, abs(a - ir)));
	c = mix(c, ink, 1.0 - smoothstep(0.27, 0.3, a));
	vec3 hl = normalize(look + vec3(-0.35, 0.4, 0.0));
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.1, 0.13, acos(clamp(dot(o, hl), -1.0, 1.0))));
	// parpadeo: el párpado baja de arriba
	float bl = fract(TIME * 0.21 + h(vec2(seed, 2.0)));
	float shut = smoothstep(0.0, 0.025, bl) * (1.0 - smoothstep(0.035, 0.06, bl));
	float lid_y = 1.0 - 2.2 * shut;
	if (o.y > lid_y && o.z > -0.2) {
		c = lid_color.rgb;
	}
	c = mix(c, ink, (1.0 - smoothstep(0.0, 0.05, abs(o.y - lid_y))) * step(0.02, shut) * step(-0.2, o.z));
	vec3 n = normalize(NORMAL);
	float lam = dot(n, normalize(vec3(-0.45, 0.6, 0.65)));
	ALBEDO = c * (lam > 0.3 ? 1.0 : (lam > -0.2 ? 0.86 : 0.7));
}
