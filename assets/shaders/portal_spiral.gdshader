shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
// Portal: espiral que gira hacia adentro con aro de tinta. Va sobre un disco plano (PlaneMesh).
uniform vec4 portal_color : source_color = vec4(0.6, 0.35, 1.0, 1.0);
uniform float speed = 2.2;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x);
	// brazos de la espiral (3) que se enroscan hacia el centro
	float sp = sin(a * 3.0 + log(r + 0.02) * 7.0 + TIME * speed * 3.0);
	float arm = smoothstep(0.0, 0.25, sp);
	vec3 dark = portal_color.rgb * 0.25;
	vec3 lite = mix(portal_color.rgb, vec3(1.0), 0.35);
	vec3 col = mix(dark, lite, arm * smoothstep(0.0, 0.35, r));
	// centro que brilla y aro exterior de tinta + color
	col = mix(col, vec3(1.0), smoothstep(0.22, 0.0, r) * 0.8);
	col = mix(col, portal_color.rgb * 1.2, smoothstep(0.78, 0.84, r));
	col = mix(col, vec3(0.07, 0.04, 0.1), smoothstep(0.92, 0.96, r));
	ALBEDO = col;
}
