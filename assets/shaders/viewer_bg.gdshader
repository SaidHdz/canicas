shader_type canvas_item;
// Fondo del visor 3D: lo de atrás desenfocado y teñido, con un brillo redondo suave y rayos
// muy tenues que se difuminan hacia afuera.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.1, 0.06, 0.14, 0.72);
uniform vec4 glow_col : source_color = vec4(1.0);
uniform float aspect = 0.5625;

void fragment() {
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int i = -4; i <= 4; i++) {
		for (int j = -4; j <= 4; j++) {
			vec2 o = vec2(float(i), float(j)) * SCREEN_PIXEL_SIZE * 7.0;
			float w = exp(-float(i * i + j * j) / 10.0);
			acc += textureLod(screen_tex, SCREEN_UV + o, 3.0).rgb * w;
			wsum += w;
		}
	}
	vec3 bg = mix(acc / wsum, tint.rgb, tint.a);
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);
	float r = length(p);
	float glow = exp(-r * r / 0.035) * 0.28 + exp(-r * r / 0.15) * 0.10;
	float ang = atan(p.y, p.x) + TIME * 0.08;
	float rays = pow(0.5 + 0.5 * cos(ang * 10.0), 3.0) * smoothstep(0.06, 0.3, r) * exp(-r * 3.2) * 0.10;
	COLOR = vec4(bg + glow_col.rgb * (glow + rays), 1.0);
}
