shader_type sky;

// Rayleigh/Mie-inspired coastal neo-noir sky dome for Godot 4.8 Mobile renderer.
// Smoothly transitions across Sunset, Night, Dawn, and Noon via uniforms.

uniform vec3 zenith_color : source_color = vec3(0.11, 0.08, 0.28);
uniform vec3 mid_color : source_color = vec3(0.56, 0.21, 0.44);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.48, 0.26);
uniform vec3 ground_color : source_color = vec3(0.08, 0.05, 0.14);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.46);
uniform float sun_size : hint_range(0.005, 0.12) = 0.042;
uniform float mie_strength : hint_range(0.0, 2.0) = 0.85;
uniform float star_visibility : hint_range(0.0, 1.0) = 0.12;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.28;
uniform vec3 sun_direction_override = vec3(0.76, 0.16, 0.62);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_ENABLED ? LIGHT0_DIRECTION : sun_direction_override);

	float elev = clamp(dir.y, -1.0, 1.0);
	float sky_t = clamp(elev, 0.0, 1.0);

	// Three-stop coastal sky gradient (Rayleigh approximation)
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.34, sky_t));
	col = mix(col, zenith_color, smoothstep(0.24, 0.92, sky_t));

	// Horizon atmospheric haze band
	float haze = exp(-abs(elev) * 9.5);
	col = mix(col, horizon_color * 1.12, haze * 0.45);

	// Mie scattering halo + crisp sun/moon disc
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie = pow(sun_dot, 8.0) * 0.38 + pow(sun_dot, 48.0) * 0.55;
	col += sun_color * mie * mie_strength;

	float disc = smoothstep(cos(sun_size * 1.25), cos(sun_size * 0.65), sun_dot);
	col += sun_color * disc * 3.2;

	// Lightweight high-altitude drifting sunset clouds
	if (dir.y > 0.02 && cloud_opacity > 0.01) {
		vec2 cuv = dir.xz / (dir.y + 0.22) * 1.6 + vec2(TIME * 0.008, TIME * 0.003);
		float n = noise2(cuv) * 0.65 + noise2(cuv * 2.3 + vec2(4.1, 1.7)) * 0.35;
		float cloud_mask = smoothstep(0.50, 0.78, n) * smoothstep(0.02, 0.22, dir.y);
		vec3 cloud_col = mix(mid_color * 1.15, sun_color * 1.25, pow(sun_dot, 3.0) * 0.75 + 0.2);
		col = mix(col, cloud_col, cloud_mask * cloud_opacity);
	}

	// Subtle night stars
	if (star_visibility > 0.01 && dir.y > 0.08) {
		vec2 suv = floor((dir.xz / (dir.y + 0.35)) * 180.0);
		float star = hash21(suv);
		float twinkle = 0.75 + 0.25 * sin(TIME * 2.5 + star * 62.0);
		float s_mask = step(0.9965, star) * smoothstep(0.08, 0.45, dir.y) * star_visibility;
		col += vec3(0.92, 0.96, 1.0) * s_mask * twinkle * 1.8;
	}

	// Below horizon bounce color for clean Fresnel reflections
	if (elev < 0.0) {
		col = mix(horizon_color * 0.72, ground_color, smoothstep(0.0, -0.35, elev));
	}

	COLOR = col;
}
