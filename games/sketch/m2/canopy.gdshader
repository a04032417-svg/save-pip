shader_type spatial;
render_mode diffuse_burley;

#include "res://m2/material_grain.gdshaderinc"

varying vec3 leaf_pos;
varying vec3 leaf_normal;

void vertex() {
	leaf_pos = VERTEX;
	leaf_normal = NORMAL;
	float breeze = sin(TIME * 1.2 + MODEL_MATRIX[3].x + VERTEX.y * 1.8);
	VERTEX.x += breeze * max(0.0, VERTEX.y + 0.12) * 0.045;
}

void fragment() {
	float leaflets = surface_grain(leaf_pos, leaf_normal, vec2(9.0, 14.0));
	float veins = surface_grain(leaf_pos, leaf_normal, vec2(26.0, 43.0));
	float cuticle = mix(leaflets, veins, 0.55);
	NORMAL = grain_normal(normalize(NORMAL), VERTEX, leaflets + veins * 0.36, 0.022);
	ALBEDO = pow(COLOR.rgb, vec3(1.55)) * mix(0.65, 1.31, smoothstep(0.16, 0.84, leaflets));
	ROUGHNESS = mix(0.42, 0.88, cuticle);
	SPECULAR = 0.31;
	BACKLIGHT = ALBEDO * 0.10;
}
