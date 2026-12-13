shader_type spatial;
render_mode unshaded, cull_back;
// Adornos 3D de las canicas (espinas, púas, cuernos, pelo): plano de 2-3 tonos como marble_flat,
// sin depender de luces de la escena (se ve igual en la mesa, en el menú y en las miniaturas).

uniform vec4 tint_color : source_color = vec4(1.0);
uniform vec4 tip_color : source_color = vec4(1.0);
uniform float tip_mix : hint_range(0.0, 1.0) = 0.0;   // punta de otro color (COLOR.a = 1 en la punta)

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 L = normalize(vec3(-0.45, 0.6, 0.65));
	float lam = dot(n, L);
	float b = lam > 0.45 ? 1.0 : (lam > -0.1 ? 0.8 : 0.6);
	vec3 c = mix(tint_color.rgb, tip_color.rgb, tip_mix * smoothstep(0.35, 0.95, COLOR.a));
	ALBEDO = c * b;
}
