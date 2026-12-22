shader_type spatial;
render_mode unshaded, cull_back;

// Pulsing emissive Art Deco neon sign shader designed to pop under
// Godot 4.8 Mobile renderer ACES Filmic tonemapping + Glow/Bloom.

uniform sampler2D sign_tex : source_color, filter_linear_mipmap;
uniform vec3 glow_color : source_color = vec3(1.0, 0.2, 0.72);
uniform float emission_energy : hint_range(0.5, 6.0) = 2.6;
uniform float pulse_speed : hint_range(0.0, 8.0) = 2.2;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.16;

void fragment() {
	vec3 tex_col = texture(sign_tex, UV).rgb;
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	float luma = max(tex_col.r, max(tex_col.g, tex_col.b));
	vec3 final_col = tex_col * emission_energy * pulse + glow_color * smoothstep(0.35, 0.9, luma) * 0.35;
	ALBEDO = final_col;
}
