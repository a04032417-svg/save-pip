shader_type spatial;
render_mode cull_disabled, depth_draw_always, diffuse_burley;

#include "res://m2/water.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

void fragment() {
	vec2 p = ocean_world.xz;
	vec3 n = swell(p);
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	vec3 view_offset = scene.xyz / scene.w - VERTEX;
	float depth = max(0.0, -(mat3(INV_VIEW_MATRIX) * view_offset).y);
	// Restrict screen-space contact to nearby geometry, including offshore rocks.
	float gap = max(0.0, -view_offset.z);
	float contact = smoothstep(0.03, 0.10, gap) * (1.0 - smoothstep(0.23, 0.78, gap))
		* step(0.00001, scene_depth);
	float shore = shoreline(p);
	float foam = max(foam_coverage(p, shore, shore) * mix(1.0, 0.64, smoothstep(0.40, 1.25, depth)),
		foam_coverage(p, 0.22, depth) * contact);
	vec3 color = sea_color(p, shore, n, normalize(CAMERA_POSITION_WORLD - ocean_world));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = mix(color, vec3(0.72, 0.87, 0.77), clamp(foam, 0.0, 0.86));
	ROUGHNESS = mix(0.39, 0.77, foam);
	SPECULAR = 0.25;
	ALPHA = 0.99;
}
