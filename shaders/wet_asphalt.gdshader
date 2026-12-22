shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Dynamic asphalt road shader with procedural puddle roughness mask
// and lightweight rain ripple micro-normals when weather switches to Rain.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0, 12.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.22;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 neon_tint : source_color = vec3(0.95, 0.36, 0.76);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 base_albedo = texture(albedo_tex, uv).rgb;
	float base_rough = texture(rough_tex, uv).r;
	vec3 base_n = texture(normal_tex, uv).rgb * 2.0 - 1.0;

	// Puddles sit smoothly where base_rough is lower
	float puddle_mask = smoothstep(0.62, 0.26, base_rough) * wetness;

	// Slightly darken wet asphalt and give puddles clean glossy sheen
	vec3 wet_col = base_albedo * mix(1.0, 0.68, wetness * (0.35 + 0.65 * puddle_mask));
	float final_rough = mix(clamp(base_rough, 0.52, 0.88), 0.12, puddle_mask * 0.88 + wetness * 0.14);

	// Subtle raindrop ripple ring distortion in puddles (only during rain)
	if (wetness > 0.45) {
		vec2 cell = fract(v_world_pos.xz * 0.85) - 0.5;
		float d = length(cell);
		float phase = fract(TIME * 1.15 + sin(dot(floor(v_world_pos.xz * 0.85), vec2(12.9, 78.2))) * 4.3);
		float ring = sin((d - phase * 0.45) * 38.0) * exp(-abs(d - phase * 0.45) * 18.0) * (1.0 - phase);
		float rip = ring * ripple_strength * puddle_mask;
		base_n.xy += normalize(cell + vec2(0.0001)) * rip * 0.25;
	}

	ALBEDO = wet_col;
	ROUGHNESS = clamp(final_rough, 0.10, 0.92);
	METALLIC = mix(0.04, 0.18, puddle_mask);
	SPECULAR = mix(0.38, 0.78, puddle_mask);
	NORMAL_MAP = base_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.18, 0.05, puddle_mask);

	// Subtle ambient neon bounce sheen on wet roads
	EMISSION = neon_tint * puddle_mask * 0.032;
}
