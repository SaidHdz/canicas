shader_type spatial;
// Calcetín afelpado (y los bultos: las canicas de adentro con lump = true usan este mismo).
// Tela con toon de 3 tonos, grano, brillo de pelusa en las orillas y sombrita alrededor de cada bulto.
render_mode unshaded, cull_back;
#include "res://assets/shaders/calcetin_inc.gdshaderinc"

uniform vec2 shadow_off = vec2(0.5, -0.5);   // hacia dónde cae la sombra de los bultos (modelo)

void vertex() {
	m_pos = c_model_pos(VERTEX, MODEL_MATRIX);
}

void fragment() {
	vec3 c = c_felt(m_pos, normalize(NORMAL), VIEW);
	if (!lump) {
		// la tela se hunde alrededor de cada canica: anillo de sombra
		float sh = 0.0;
		for (int i = 0; i < 8; i++) {
			if (bumps[i].w < 0.5) {
				continue;
			}
			// sombra corrida hacia el lado contrario de la luz + un anillito parejo en la base
			float d = length(m_pos.xy - bumps[i].xy - shadow_off);
			float d0 = length(m_pos.xy - bumps[i].xy);
			sh = max(sh, 1.0 - smoothstep(bump_r * 0.8, bump_r * 1.25, d));
			sh = max(sh, 0.45 * (1.0 - smoothstep(bump_r * 0.9, bump_r * 1.3, d0)));
		}
		c *= 1.0 - sh * 0.38;
	}
	ALBEDO = c;
}
