shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float waves = sin(p.x * 0.83 + p.y * 1.48 + sin(p.x * 0.9 - TIME * 0.7) * 0.72 + TIME * 1.1);
	float streaks = smoothstep(0.86, 0.98, waves) * smoothstep(0.22, 0.86, sin(p.x * 1.46 - p.y * 0.42));
	float currents = 0.5 + 0.5 * sin(p.y * 0.32 + p.x * 0.17 + sin(p.x * 0.53) + TIME * 0.3);
	float distance_fade = smoothstep(12.0, 70.0, distance(p, CAMERA_POSITION_WORLD.xz));
	ALBEDO = mix(vec3(0.008, 0.145, 0.25), vec3(0.013, 0.31, 0.38), currents * 0.82);
	ALBEDO = mix(ALBEDO, vec3(0.20, 0.59, 0.65), streaks * 0.42 * (1.0 - distance_fade));
	ALBEDO = mix(ALBEDO, vec3(0.06, 0.25, 0.43), distance_fade * 0.85);
	ROUGHNESS = 1.0;
}
