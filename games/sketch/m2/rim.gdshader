shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded;

void fragment() {
	float edge = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	float top = smoothstep(-0.43, 0.85, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	ALBEDO = mix(vec3(0.14, 0.28, 0.52), vec3(0.50, 0.77, 0.97), top);
	ALPHA = edge * mix(0.11, 0.19, top);
}
