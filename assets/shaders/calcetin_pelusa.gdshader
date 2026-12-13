shader_type spatial;
// Capa de pelusa: un cascarón un poco más grande que se agujera con ruido fino; se notan pelitos
// sueltos sobre todo de canto. Va como next_pass del calcetín y de los bultos.
render_mode unshaded, cull_back, depth_prepass_alpha;
#include "res://assets/shaders/calcetin_inc.gdshaderinc"

uniform float fuzz_len = 0.16;
uniform float density : hint_range(0.0, 1.0) = 0.42;
uniform float fiber_freq = 30.0;

void vertex() {
	m_pos = c_model_pos(VERTEX, MODEL_MATRIX);
	VERTEX += NORMAL * fuzz_len;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	float h = c_hash(floor(m_pos * fiber_freq));
	float keep = density * (0.25 + 0.75 * pow(1.0 - ndv, 1.5));
	if (h > keep) {
		discard;
	}
	float ndl = dot(n, normalize(light_dir));
	ALBEDO = c_cloth(m_pos) * mix(0.7, 1.08, smoothstep(-0.05, 0.4, ndl)) + 0.04;
}
