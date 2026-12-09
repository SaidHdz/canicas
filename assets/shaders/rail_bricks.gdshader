shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_disabled;
// Banda fusión: base + cojín continuos y ladrillos que rebotan con los golpes.
// brick_data (1 px por ladrillo): r = desplazamiento hacia afuera (codificado 0.5 = 0), g = aplastado.
#include "res://assets/shaders/rail_bricks_inc.gdshaderinc"
uniform vec4 tint_color : source_color = vec4(0.85, 0.42, 0.3, 1.0);
uniform vec4 cushion_color : source_color = vec4(0.3, 0.2, 0.42, 1.0);
uniform float shadow_tint = 0.66;
uniform float rim_strength = 0.14;
uniform float ink_rim_darkness = 0.22;
varying vec2 v_part;

void vertex() {
	v_part = UV;
	VERTEX = rail_displace(VERTEX, UV, UV2, COLOR, TIME);
}

void fragment() {
	vec3 base;
	if (v_part.y > 1.5) {
		base = cushion_color.rgb;
	} else if (v_part.y > 0.5) {
		base = tint_color.rgb * 0.55;
	} else {
		float t = v_part.x;
		base = t < 0.5 ? tint_color.rgb : (t < 1.5 ? tint_color.rgb * 0.86 : mix(tint_color.rgb, vec3(1.0), 0.12));
	}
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
