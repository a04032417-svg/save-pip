shader_type spatial;
render_mode cull_disabled, depth_draw_always, diffuse_burley;

#include "res://m2/water.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

void fragment() {
	vec2 p = ocean_world.xz;
	vec3 n = swell(p);
	float shore = shoreline(p);
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	float gap = max(0.0, -scene.z / scene.w + VERTEX.z);
	float depth = mix(shore, min(gap, shore), 1.0 - step(6.0, shore));
	// Use actual water contact so offshore rocks get foam beyond the island outlines.
	float contact = (1.0 - smoothstep(0.11, 0.43, abs(gap - 0.29))) * step(0.03, gap);
	vec3 color = sea_color(p, shore, depth, n, normalize(CAMERA_POSITION_WORLD - ocean_world));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = mix(color, vec3(0.88, 0.99, 0.96), contact * 0.76);
	ROUGHNESS = mix(0.30, 0.55, contact);
	SPECULAR = 0.30;
	EMISSION = ALBEDO * 0.10;
	ALPHA = 0.99;
}
