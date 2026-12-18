shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight animated water shader for deep-water channels.
// Features dual-scrolling wave ripples, Fresnel sky/environment tint, and subtle shore foam.
// Designed for high performance in 2P split-screen and future Android builds.

uniform vec4 deep_color : source_color = vec4(0.05, 0.19, 0.36, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.11, 0.34, 0.54, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.45, 0.68, 0.88, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.92, 0.96, 1.0);
uniform float wave_speed_a : hint_range(0.05, 2.0) = 0.45;
uniform float wave_speed_b : hint_range(0.05, 2.0) = 0.32;
uniform float wave_scale : hint_range(0.5, 10.0) = 2.6;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.55;
uniform float foam_strength : hint_range(0.0, 1.0) = 0.28;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * 0.18 * wave_scale;
	vec2 uv_a = p + vec2(TIME * wave_speed_a, TIME * wave_speed_a * 0.6);
	vec2 uv_b = p * 1.35 + vec2(-TIME * wave_speed_b * 0.7, TIME * wave_speed_b);

	// Dual-scrolling analytic ripple heights
	float wave_a = sin(uv_a.x * 2.4 + cos(uv_a.y * 1.9)) * 0.5 + 0.5;
	float wave_b = cos(uv_b.y * 2.8 - sin(uv_b.x * 2.1)) * 0.5 + 0.5;
	float ripple = mix(wave_a, wave_b, 0.5);

	// Subtle perturbed normal for specular glints
	float nx = (cos(uv_a.x * 2.4) - sin(uv_b.x * 2.1)) * 0.08;
	float nz = (sin(uv_a.y * 1.9) + cos(uv_b.y * 2.8)) * 0.08;
	NORMAL_MAP = normalize(vec3(nx, nz, 1.0)) * 0.5 + 0.5;

	// Fresnel sky/environment tint
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, ripple * 0.65);
	vec3 water_col = mix(base_col, sky_tint.rgb, fresnel * reflection_strength);

	// Subtle shore/crest foam near tile borders and wave peaks
	vec2 edge_dist = min(UV, 1.0 - UV);
	float edge_mask = 1.0 - smoothstep(0.0, 0.14, min(edge_dist.x, edge_dist.y));
	float crest_foam = smoothstep(0.76, 0.96, ripple) * 0.35;
	float foam = clamp((edge_mask * 0.55 + crest_foam) * foam_strength, 0.0, 1.0);

	ALBEDO = mix(water_col, foam_color.rgb, foam);
	ROUGHNESS = mix(0.24, 0.08, reflection_strength);
	METALLIC = mix(0.05, 0.25, reflection_strength);
	SPECULAR = 0.65;
}
