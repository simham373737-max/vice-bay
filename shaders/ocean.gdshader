shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Mobile-efficient layered animated ocean with Fresnel sky reflection,
// turquoise coastal depth tint, and pulsing shoreline foam.

uniform vec3 shallow_color : source_color = vec3(0.08, 0.74, 0.76);
uniform vec3 deep_color : source_color = vec3(0.03, 0.22, 0.42);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 1.0);
uniform vec3 sky_reflect_color : source_color = vec3(0.98, 0.56, 0.42);
uniform float wave_height : hint_range(0.0, 1.0) = 0.26;
uniform float wave_speed : hint_range(0.1, 3.0) = 1.05;
uniform float shore_base_x = 56.0;
uniform float roughness_val : hint_range(0.02, 0.5) = 0.09;

varying vec3 v_world_pos;

float wave_fn(vec2 p, float t) {
	float w = 0.0;
	w += sin(p.x * 0.14 + t * 1.2 + p.y * 0.06) * 0.50;
	w += sin(p.y * 0.19 - t * 0.95 + p.x * 0.08) * 0.32;
	w += sin((p.x + p.y) * 0.31 + t * 1.7) * 0.18;
	return w;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float t = TIME * wave_speed;
	float h = wave_fn(wp.xz, t) * wave_height;
	VERTEX.y += h;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos.xz;

	// Lightweight analytic normal from two offset wave derivatives
	float eps = 0.45;
	float h0 = wave_fn(p, t);
	float hx = wave_fn(p + vec2(eps, 0.0), t);
	float hz = wave_fn(p + vec2(0.0, eps), t);
	vec3 n = normalize(vec3((h0 - hx) * 1.35, 1.0, (h0 - hz) * 1.35));

	// Approximate Vice Beach coastline curve matching TerrainHeight.get_shore_x()
	float shore_x = shore_base_x + sin(p.y * 0.0085) * 9.0 + cos(p.y * 0.021) * 2.5;
	float dist_shore = p.x - shore_x;

	// Marina island circular shallow ring around (174, -96)
	float island_dist = length(p - vec2(174.0, -96.0)) - 26.0;
	float eff_dist = min(dist_shore, island_dist);

	float depth_t = clamp(eff_dist / 58.0, 0.0, 1.0);
	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, depth_t));

	// Fresnel sunset sky reflection
	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), n), 0.0, 1.0), 3.6);
	water_col = mix(water_col, sky_reflect_color, fresnel * 0.62);

	// Pulsing shoreline foam band + gentle wave crest sparkle
	float foam_pulse = sin(eff_dist * 1.4 - t * 2.6 + sin(p.y * 0.16) * 1.6);
	float shore_foam = smoothstep(5.5, 0.0, abs(eff_dist)) * smoothstep(0.15, 0.75, foam_pulse);
	float edge_foam = smoothstep(1.8, -0.4, eff_dist) * 0.65;
	float crest_foam = smoothstep(0.72, 0.98, h0) * 0.18;
	float total_foam = clamp(shore_foam + edge_foam + crest_foam, 0.0, 0.88);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ROUGHNESS = mix(roughness_val, 0.65, total_foam);
	METALLIC = 0.08;
	SPECULAR = 0.78;
}
