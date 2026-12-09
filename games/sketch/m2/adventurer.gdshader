shader_type spatial;
render_mode specular_disabled;

uniform sampler2D palette : source_color, filter_nearest, hint_default_white;
uniform vec4 base_color : source_color = vec4(1.0);

void fragment() {
	ALBEDO = texture(palette, UV).rgb * base_color.rgb;
	float rim = smoothstep(0.54, 0.94, 1.0 - max(dot(NORMAL, VIEW), 0.0));
	EMISSION = vec3(0.56, 0.78, 1.0) * rim * 0.055;
}

void light() {
	float diffuse = max(dot(NORMAL, LIGHT), 0.0);
	float ramp = mix(diffuse, smoothstep(0.08, 0.72, diffuse), 0.63);
	DIFFUSE_LIGHT += LIGHT_COLOR * ramp * ATTENUATION / PI;
}
