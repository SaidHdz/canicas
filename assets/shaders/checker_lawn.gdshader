shader_type spatial;
render_mode unshaded, cull_disabled;
// Suelo de fuera de la mesa: cuadros de dos tonos (estilo pelota de cuadros) con la
// cuadrícula de prototipo encima, en coordenadas de mundo para que no se estire.

uniform sampler2D grid_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 color_a : source_color = vec4(0.47, 0.74, 0.38, 1.0);
uniform vec4 color_b : source_color = vec4(0.37, 0.63, 0.31, 1.0);
uniform float square_size = 3.0;
uniform float grid_tile = 2.0;
uniform float grid_strength = 0.55;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz / square_size;
	// tablero de ajedrez con borde suavizado
	vec2 f = fract(p) - 0.5;
	vec2 w = fwidth(p) * 0.75;
	vec2 s = smoothstep(-w, w, f) * 2.0 - 1.0;
	float checker = 0.5 - 0.5 * s.x * s.y;
	vec3 col = mix(color_a.rgb, color_b.rgb, checker);
	// líneas de la cuadrícula de prototipo
	vec3 g = texture(grid_tex, v_world.xz / grid_tile).rgb;
	col *= mix(vec3(1.0), g, grid_strength);
	ALBEDO = col;
}
