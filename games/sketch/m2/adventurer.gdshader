shader_type spatial;
render_mode specular_disabled;

uniform sampler2D palette : source_color, filter_nearest, hint_default_white;
uniform vec4 base_color : source_color = vec4(1.0);
uniform bool navy_armor = false;

void fragment() {
	vec3 pigment = texture(palette, UV).rgb * base_color.rgb;
	float metal = smoothstep(0.0, 0.09, pigment.b - pigment.r) * (1.0 - smoothstep(0.11, 0.27, abs(pigment.r - pigment.g)));
	if (navy_armor) {
		pigment = mix(pigment, pigment * vec3(0.34, 0.59, 0.84) + vec3(0.008, 0.037, 0.077), metal * 0.84);
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = smoothstep(0.38, 0.94, 1.0 - facing);
	float upper = smoothstep(-0.3, 0.75, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	vec3 rim_color = mix(vec3(0.11, 0.24, 0.47), vec3(0.79, 0.88, 1.0), upper);
	EMISSION = rim_color * rim * mix(0.24, 0.41, upper);
	ALBEDO = pigment;
	ROUGHNESS = mix(0.86, 0.49, metal);
}

void light() {
	float diffuse = max(dot(NORMAL, LIGHT), 0.0);
	float ramp = mix(diffuse, smoothstep(0.08, 0.72, diffuse), 0.63);
	DIFFUSE_LIGHT += LIGHT_COLOR * ramp * ATTENUATION / PI;
}
