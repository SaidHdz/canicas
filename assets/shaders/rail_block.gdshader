shader_type spatial;
render_mode diffuse_toon, specular_toon;
// Bloques de la banda (MultiMesh): respiran en el GPU. INSTANCE_CUSTOM.r = fase.
uniform vec4 tint_color : source_color = vec4(1.0);
uniform float shadow_tint = 0.66;
uniform float rim_strength = 0.14;
uniform float ink_rim_darkness = 0.22;

void vertex() {
	float b = sin(TIME * 2.4 + INSTANCE_CUSTOM.r * 6.283) * 0.045;
	VERTEX.y = (VERTEX.y + 0.5) * (1.0 + b) - 0.5;
}

void fragment() {
	vec3 base = tint_color.rgb;
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	base = mix(base * (1.0 - ink_rim_darkness), base, smoothstep(0.14, 0.26, ndotv));
	ALBEDO = base;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band1 = smoothstep(-0.08, -0.02, ndotl);
	float band2 = smoothstep(0.38, 0.44, ndotl);
	float shade = mix(shadow_tint, 0.82, band1);
	shade = mix(shade, 0.98, band2);
	vec3 lit = ALBEDO * LIGHT_COLOR * ATTENUATION * shade * 0.30;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(0.0, 0.2, ndotl);
	lit += vec3(1.0, 0.96, 0.88) * step(0.38, rim) * rim_strength * 0.18;
	DIFFUSE_LIGHT += lit;
}
