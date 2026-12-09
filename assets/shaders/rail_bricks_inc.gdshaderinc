uniform sampler2D brick_data : filter_nearest, repeat_disable;

vec3 rail_displace(vec3 v, vec2 uv, vec2 uv2, vec4 col, float time) {
	if (uv.y < 0.5 && uv2.x >= 0.0) {
		vec4 d = texelFetch(brick_data, ivec2(int(uv2.x + 0.5), 0), 0);
		float off = d.r * 2.0 - 1.0;
		float sq = d.g;
		float b = sin(time * 2.4 + uv2.y * 6.283) * 0.03;
		v.y = 0.3 + (v.y - 0.3) * (1.0 + b - sq * 0.4);
		vec2 o = col.rg * 2.0 - 1.0;
		v.xz += o * off;
	}
	return v;
}
