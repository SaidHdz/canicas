shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Banda plana alrededor del fieltro. UV.x = 0 en el borde del fieltro, 1 afuera.
uniform vec4 rail_color : source_color = vec4(0.62, 0.52, 0.80, 1.0);
uniform vec4 ink_color : source_color = vec4(0.12, 0.07, 0.07, 1.0);
uniform float width = 1.0;

void fragment() {
	float d = UV.x * width;
	float aa = fwidth(d) * 1.2;
	vec3 rc = rail_color.rgb * mix(1.0, 0.86, UV.x);
	float edge = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, min(d, width - d));
	ALBEDO = mix(rc, ink_color.rgb, edge);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.05, 0.08, ndotl) * smoothstep(0.35, 0.65, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * mix(0.80, 1.0, band) * 0.32;
}
