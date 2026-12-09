shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;

void fragment() {
	float radial = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.029, 0.066, 0.095);
	ALPHA = (1.0 - smoothstep(0.17, 0.98, radial)) * 0.37;
}
