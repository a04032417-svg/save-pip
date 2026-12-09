shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://m2/water.gdshaderinc"

void fragment() {
	float shore = shoreline(ocean_world.xz);
	vec3 n = swell(ocean_world.xz);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = sea_color(ocean_world.xz, shore, shore, n, normalize(CAMERA_POSITION_WORLD - ocean_world));
	ROUGHNESS = 0.53;
	SPECULAR = 0.13;
}
