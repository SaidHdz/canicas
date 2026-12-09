shader_type spatial;
render_mode unshaded, cull_disabled;
// Mismo estilo que las canicas planas: 2 tonos + trama de puntos en la sombra, con textura.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0);
uniform float dot_px = 5.0;

vec3 shade(vec3 c, float lam, vec2 fc) {
	float shadow = 1.0 - smoothstep(-0.03, 0.03, lam + 0.05);
	vec2 g = fract(fc / dot_px) - 0.5;
	float band = clamp((0.45 - lam) / 0.5, 0.0, 1.0);
	float dotr = band * 0.62;
	float ht = 1.0 - smoothstep(dotr - 0.08, dotr + 0.08, length(g));
	vec3 dark = c * 0.62 + vec3(0.02, 0.0, 0.06);
	return mix(c, dark, max(shadow, ht * step(0.05, band)));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) n = -n;
	vec3 L = normalize(vec3(-0.45, 0.6, 0.65));
	float lam = dot(n, L);
	vec3 c = texture(albedo_tex, UV).rgb * tint_color.rgb;
	c = shade(c, lam, FRAGCOORD.xy);
	// orilla oscurita (como las canicas)
	c *= mix(0.82, 1.0, smoothstep(0.0, 0.35, abs(n.z)));
	ALBEDO = c;
}
