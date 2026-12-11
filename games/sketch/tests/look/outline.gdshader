shader_type spatial;
// Visual identity mockups: an outline drawn as a slightly grown back-face shell.
render_mode cull_front, unshaded, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.16, 0.13, 0.22, 1.0);
uniform float width = 0.03;

void vertex() {
	VERTEX += normalize(NORMAL) * width;
}

void fragment() {
	ALBEDO = ink.rgb;
}
