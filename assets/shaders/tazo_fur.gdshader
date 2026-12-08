shader_type spatial;
render_mode cull_back, specular_disabled;
// Capa de pelo para Tazos de PELUCHE: se apilan varias pasadas (shell_t 0..1) empujadas
// sobre la normal; cada hebra se corta antes en las capas altas, así el borde queda afelpado.

uniform int part : hint_range(0, 2) = 0;
uniform float shell_t : hint_range(0.0, 1.0) = 0.5;
uniform float fur_len = 0.04;
uniform vec4 art_color : source_color = vec4(1.0, 0.8, 0.2, 1.0);
uniform vec4 art_color2 : source_color = vec4(0.2, 0.5, 1.0, 1.0);
uniform sampler2D character_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_character = false;
uniform vec4 shadow_color : source_color = vec4(0.42, 0.36, 0.62, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	// las hebras caen un poco hacia abajo (gravedad) en las capas altas
	VERTEX += NORMAL * fur_len * shell_t;
	VERTEX.y -= fur_len * 0.25 * shell_t * shell_t;
}

void fragment() {
	if (part == 1) {
		discard;
	}
	vec2 duv = part == 0 ? UV * 115.0 : vec2(UV.x * 480.0, UV.y * 28.0);
	vec2 cell = floor(duv);
	vec2 f = fract(duv) - 0.5 + (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.4;
	float h = hash(cell);
	float rad = mix(0.55, 0.12, shell_t);
	if (length(f) > rad || shell_t > h * 0.85 + 0.15) {
		discard;
	}
	vec3 col;
	// cada hebra se inclina al azar: difumina el dibujo como la felpa
	vec2 lean = (vec2(hash(cell + 1.3), hash(cell + 9.1)) - 0.5) * 0.03 * shell_t;
	vec2 uv = UV + lean;
	if (part == 0) {
		vec2 p = uv - 0.5;
		float r = length(p) * 2.0;
		float a = atan(p.y, p.x);
		float rays = step(0.5, fract(a * 14.0 / 6.2831 + r * 0.25));
		col = mix(art_color2.rgb, mix(art_color2.rgb, art_color.rgb, 0.35), rays * 0.5);
		if (has_character) {
			vec4 ch = texture(character_tex, uv);
			col = mix(col, ch.rgb, ch.a);
		}
		col = mix(col, vec3(0.05, 0.04, 0.08), step(0.955, r));
	} else {
		col = vec3(0.93, 0.88, 0.78);
	}
	col = mix(col, vec3(1.0, 0.97, 0.95), 0.12);
	// raíz más oscura, punta más clara
	col *= mix(0.62, 1.15, shell_t);
	ALBEDO = col;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float b1 = smoothstep(-0.4, 0.2, ndl);
	float b2 = smoothstep(0.2, 0.7, ndl);
	vec3 shade = mix(shadow_color.rgb * 0.75, vec3(0.86), b1);
	shade = mix(shade, vec3(1.04), b2);
	DIFFUSE_LIGHT += ALBEDO * shade * LIGHT_COLOR * ATTENUATION * 0.32;
}
