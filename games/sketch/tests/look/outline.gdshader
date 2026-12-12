shader_type spatial;
// Visual identity mockups: an outline drawn as a slightly grown back-face shell.
render_mode cull_front, unshaded, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.16, 0.13, 0.22, 1.0);
uniform float width = 0.03;
// 0: push along the normal (smooth shapes); 1: grow from the mesh centre (boxes: no split-edge gaps).
uniform int mode = 0;
uniform vec3 centre = vec3(0.0);

void vertex() {
	if (mode == 1) {
		vec3 away = VERTEX - centre;
		VERTEX += normalize(away) * width * 1.4;
	} else {
		VERTEX += normalize(NORMAL) * width;
	}
}

void fragment() {
	ALBEDO = ink.rgb;
}
