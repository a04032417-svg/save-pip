shader_type spatial;

void fragment() {
	float tread = smoothstep(0.87, 0.95, fract(UV.y * 8.0));
	float gauge = abs(UV.x - 0.5) * 2.0;
	float border = smoothstep(0.77, 0.88, gauge);
	float fleck = fract(sin(dot(floor(UV * 240.0), vec2(27.19, 61.14))) * 4173.644);
	vec3 ground = mix(vec3(0.66, 0.84, 0.83), vec3(0.30, 0.67, 0.68), tread * 0.53);
	ground = mix(ground, vec3(0.10, 0.49, 0.49), border);
	ALBEDO = ground * (0.88 + 0.13 * fleck);
	EMISSION = vec3(0.045, 0.089, 0.08) * border;
	ROUGHNESS = 0.76;
}
