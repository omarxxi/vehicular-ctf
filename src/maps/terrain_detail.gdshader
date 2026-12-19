shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.42, 0.48, 0.36, 1.0);
uniform vec4 accent_color : source_color = vec4(0.34, 0.39, 0.29, 1.0);
uniform float noise_scale = 0.085;
uniform float detail_strength = 0.16;
uniform float roughness_val = 0.90;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_w = world_pos.xz * noise_scale;
	float n1 = value_noise(uv_w);
	float n2 = value_noise(uv_w * 3.7 + vec2(11.3, 5.7));
	float n = clamp(n1 * 0.68 + n2 * 0.32, 0.0, 1.0);
	vec3 col = mix(base_color.rgb, accent_color.rgb, n * (0.55 + detail_strength));
	ALBEDO = col;
	ROUGHNESS = roughness_val;
	METALLIC = 0.02;
}
