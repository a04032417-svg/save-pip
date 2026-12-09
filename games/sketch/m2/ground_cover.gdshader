shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 root_color : source_color = vec4(0.08, 0.26, 0.12, 1.0);
uniform vec4 tip_color : source_color = vec4(0.49, 0.73, 0.20, 1.0);
uniform bool sway = true;
varying float blade_height;
varying float tint;

void vertex() {
	vec3 pivot = MODEL_MATRIX[3].xyz;
	blade_height = clamp(VERTEX.y * 2.0, 0.0, 1.0);
	tint = 0.74 + 0.26 * fract(sin(dot(pivot.xz, vec2(12.11, 8.53))) * 9513.24);
	if (sway) {
		float gust = sin(TIME * 1.9 + pivot.x * 0.69 + pivot.z * 0.84);
		VERTEX.xz += vec2(0.14, 0.085) * gust * blade_height * blade_height;
	}
}

void fragment() {
	ALBEDO = mix(root_color.rgb, tip_color.rgb, smoothstep(0.02, 0.91, blade_height)) * tint;
	ROUGHNESS = 0.82;
	EMISSION = ALBEDO * 0.085;
}
