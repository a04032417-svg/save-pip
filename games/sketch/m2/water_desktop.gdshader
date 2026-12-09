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
	float shore = shoreline(p);
	// The distance field follows both cliffs and offshore rocks. Depth softens the
	// wash at submerged geometry without imprinting the geometry's screen pixels.
	float foam = foam_coverage(p, shore, shore) * mix(1.0, 0.83, smoothstep(0.1, 1.15, depth));
	vec3 color = sea_color(p, shore, n, normalize(CAMERA_POSITION_WORLD - ocean_world));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = mix(color, vec3(0.72, 0.87, 0.77), clamp(foam, 0.0, 0.86));
	ROUGHNESS = mix(0.39, 0.77, foam);
	SPECULAR = 0.25;
	ALPHA = 0.99;
}
