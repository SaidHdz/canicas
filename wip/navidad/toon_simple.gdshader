shader_type spatial;
render_mode ambient_light_disabled;   // sin luz ambiente: el mismo tono en el juego que en las pruebas
// Toon de dos tonos para cosas del mapa de prueba (regalos): luz = color, sombra = color oscuro azulado.
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 shadow_tint : source_color = vec4(0.45, 0.50, 0.75, 1.0);
void fragment() {
	ALBEDO = color.rgb;
}
void light() {
	float lit = smoothstep(0.02, 0.10, dot(NORMAL, LIGHT)) * smoothstep(0.35, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += mix(shadow_tint.rgb, vec3(1.0), lit) * LIGHT_COLOR / PI;   // Godot multiplica por ALBEDO al final
}
