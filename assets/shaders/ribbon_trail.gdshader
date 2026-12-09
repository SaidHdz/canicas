shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 p0 = vec3(0.0);
uniform vec3 p1 = vec3(0.0);
uniform vec3 p2 = vec3(0.0);
uniform vec3 p3 = vec3(0.0);
uniform float base_width = 0.76;
uniform vec4 trail_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

vec3 sample_curve(float t) {
	float omt = 1.0 - t;
	return omt * omt * omt * p0
		+ 3.0 * omt * omt * t * p1
		+ 3.0 * omt * t * t * p2
		+ t * t * t * p3;
}

void vertex() {
	float t = clamp(UV.y, 0.0, 1.0);
	vec3 center = sample_curve(t);
	vec3 c_prev = sample_curve(max(t - 0.05, 0.0));
	vec3 c_next = sample_curve(min(t + 0.05, 1.0));
	vec3 raw_dir = c_next - c_prev;
	raw_dir.y = 0.0;
	vec3 fwd = length(raw_dir) > 0.0001 ? normalize(raw_dir) : vec3(0.0, 0.0, 1.0);
	vec3 side = vec3(-fwd.z, 0.0, fwd.x);
	float w = base_width * 0.5 * (1.0 - t);
	VERTEX = center + side * ((UV.x * 2.0 - 1.0) * w);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

uniform bool fade_tail = false;

void fragment() {
	ALBEDO = trail_color.rgb;
	if (fade_tail) {
		ALPHA = trail_color.a * (1.0 - UV.y);
	}
}
