shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://m2/water.gdshaderinc"

void fragment() {
	float shore = shoreline(ocean_world.xz);
	vec3 n = swell(ocean_world.xz);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec3 color = sea_color(ocean_world.xz, shore, n, normalize(CAMERA_POSITION_WORLD - ocean_world));
	ALBEDO = mix(color, vec3(0.72, 0.87, 0.77), clamp(foam_coverage(ocean_world.xz, shore, shore), 0.0, 0.86));
	ROUGHNESS = 0.53;
	SPECULAR = 0.13;
}
