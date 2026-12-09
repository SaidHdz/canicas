shader_type spatial;
// Resplandor aditivo del impacto: "ilumina" la mesa alrededor del choque (la escena no tiene luces).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 glow_color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform float energy = 1.0;      // 1 -> 0 mientras se apaga
uniform float rays = 9.0;        // rayitos suaves en el halo

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float ang = atan(p.y, p.x);
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 3.0);
	float core = pow(clamp(1.0 - d * 2.6, 0.0, 1.0), 1.5);
	float ray = rays > 0.5 ? pow(abs(cos(ang * rays * 0.5)), 40.0) * clamp(1.0 - d, 0.0, 1.0) : 0.0;
	vec3 c = glow_color.rgb * (halo * 0.7 + ray * 0.6) + vec3(1.0, 0.97, 0.85) * core * 0.8;
	ALBEDO = c * energy;
	ALPHA = 1.0;
}
