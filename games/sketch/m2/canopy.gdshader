shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://m2/material_grain.gdshaderinc"

varying vec3 leaf_pos;

void vertex() {
	leaf_pos = VERTEX;
	float breeze = sin(TIME * 1.2 + MODEL_MATRIX[3].x + VERTEX.y * 1.8);
	VERTEX.x += breeze * max(0.0, VERTEX.y + 0.12) * 0.045;
}

void fragment() {
	vec2 p = leaf_pos.xz + leaf_pos.y * vec2(0.77, 0.44);
	float veins = grain_noise(p * vec2(22.0, 51.0));
	float cuticle = grain_noise(p.yx * 71.0);
	NORMAL = grain_normal(normalize(NORMAL), VERTEX, veins, 0.009);
	ALBEDO = pow(COLOR.rgb, vec3(1.7)) * mix(0.70, 1.17, veins);
	ROUGHNESS = mix(0.42, 0.88, cuticle);
	SPECULAR = 0.31;
	BACKLIGHT = ALBEDO * 0.10;
}
