shader_type spatial;
// Suelo nevado (PRUEBA): montoncitos de nieve con dos tonos (sombra azulita), destellos que brillan
// de vez en cuando y la sombra de lo que tenga encima (recibe sombras de la luz).
uniform vec4 snow_hi : source_color = vec4(0.97, 0.98, 1.0, 1.0);
uniform vec4 snow_mid : source_color = vec4(0.90, 0.93, 1.0, 1.0);
uniform vec4 snow_shadow : source_color = vec4(0.62, 0.71, 0.93, 1.0);
uniform float drift_scale = 0.22;
uniform float sparkle_density = 0.06;

varying vec3 v_world;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz * drift_scale;
	float h = fbm(p);
	// luz falsa de los montoncitos: pendiente hacia la luz (arriba a la izquierda)
	float e = 0.05;
	float hx = fbm(p + vec2(e, 0.0)) - h;
	float hz = fbm(p + vec2(0.0, e)) - h;
	float slope = (-hx - hz) / e;
	float band = smoothstep(-0.35, -0.12, slope);
	vec3 col = mix(snow_hi.rgb, mix(snow_mid.rgb, snow_hi.rgb, band), 0.55);   // montoncitos suaves
	// huequitos más azules en lo bajo
	col = mix(col, snow_mid.rgb * 0.97, smoothstep(0.42, 0.32, h) * 0.35);
	// destellos
	vec2 cell = floor(v_world.xz * 2.2);
	vec2 f = fract(v_world.xz * 2.2) - 0.5;
	float hs = hash(cell);
	float tw = step(1.0 - sparkle_density, hs) * smoothstep(0.6, 1.0, sin(TIME * (1.5 + hs * 3.0) + hs * 40.0));
	float star = max(1.0 - smoothstep(0.0, 0.05, abs(f.x)) - smoothstep(0.0, 0.25, abs(f.y)), 0.0)
		+ max(1.0 - smoothstep(0.0, 0.05, abs(f.y)) - smoothstep(0.0, 0.25, abs(f.x)), 0.0);
	col = mix(col, vec3(1.0), clamp(star * tw, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(0.35, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += mix(snow_shadow.rgb / max(snow_hi.rgb, vec3(0.01)), vec3(1.0), lit) * LIGHT_COLOR / PI;   // Godot multiplica por ALBEDO al final
}
