shader_type spatial;
// Contorno de tinta del calcetín y de los bultos, con grosor que cambia con ruido: orilla peludita.
render_mode cull_front, unshaded;
#include "res://assets/shaders/calcetin_inc.gdshaderinc"

uniform vec4 outline_color : source_color = vec4(0.07, 0.04, 0.1, 1.0);
uniform float outline_width = 0.16;
uniform float fuzz = 0.9;      // qué tanto varía el grosor

void vertex() {
	m_pos = c_model_pos(VERTEX, MODEL_MATRIX);
	float j = c_noise(m_pos * 9.0) * 0.6 + c_hash(floor(m_pos * 26.0)) * 0.4;
	VERTEX += NORMAL * outline_width * (1.0 - fuzz * 0.5 + fuzz * j);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
