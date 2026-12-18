shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Continuous world-space animated water shader for deep-water channels.
// Uses pure world_pos.xz coordinates (zero per-tile UV seams/checkerboard) with
// dual-scrolling wave ripples, Fresnel sky/environment tint, and subtle wave-crest foam.

uniform vec4 deep_color : source_color = vec4(0.05, 0.19, 0.36, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.11, 0.34, 0.54, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.45, 0.68, 0.88, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.92, 0.96, 1.0);
uniform float wave_speed_a : hint_range(0.05, 2.0) = 0.42;
uniform float wave_speed_b : hint_range(0.05, 2.0) = 0.29;
uniform float wave_scale : hint_range(0.5, 10.0) = 1.6;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.55;
uniform float foam_strength : hint_range(0.0, 1.0) = 0.24;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Pure world-space UVs so ripples scroll seamlessly across tile boundaries
	vec2 p = world_pos.xz * 0.14 * wave_scale;
	vec2 uv_a = p + vec2(TIME * wave_speed_a, TIME * wave_speed_a * 0.55);
	vec2 uv_b = p * 1.42 + vec2(-TIME * wave_speed_b * 0.65, TIME * wave_speed_b);
	vec2 uv_c = p * 0.62 + vec2(TIME * 0.18, -TIME * 0.22);

	float wave_a = sin(uv_a.x * 2.2 + cos(uv_a.y * 1.8)) * 0.5 + 0.5;
	float wave_b = cos(uv_b.y * 2.6 - sin(uv_b.x * 2.0)) * 0.5 + 0.5;
	float swell = sin(uv_c.x * 1.4 + uv_c.y * 1.1) * 0.5 + 0.5;
	float ripple = mix(mix(wave_a, wave_b, 0.5), swell, 0.3);

	// Analytic world-space normal perturbation
	float nx = (cos(uv_a.x * 2.2) - sin(uv_b.x * 2.0)) * 0.07;
	float nz = (sin(uv_a.y * 1.8) + cos(uv_b.y * 2.6)) * 0.07;
	NORMAL_MAP = normalize(vec3(nx, nz, 1.0)) * 0.5 + 0.5;

	// Fresnel sky/environment tint
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, ripple * 0.68);
	vec3 water_col = mix(base_col, sky_tint.rgb, fresnel * reflection_strength);

	// Seamless world-space wave-crest foam (no per-tile UV border seams)
	float crest_foam = smoothstep(0.78, 0.96, ripple) * foam_strength;

	ALBEDO = mix(water_col, foam_color.rgb, crest_foam);
	ROUGHNESS = mix(0.22, 0.08, reflection_strength);
	METALLIC = mix(0.05, 0.25, reflection_strength);
	SPECULAR = 0.65;
}
