shader_type spatial;

#include "res://m2/material_grain.gdshaderinc"

uniform vec4 pigment : source_color = vec4(1.0);
uniform bool brass = false;
varying vec3 piece_pos;
varying vec3 piece_normal;

void vertex() {
	piece_pos = VERTEX;
	piece_normal = NORMAL;
}

void fragment() {
	float pores = surface_grain(piece_pos, piece_normal, vec2(39.0, 54.0));
	float streak = surface_grain(piece_pos, piece_normal, vec2(5.0, 50.0));
	float grain = sin(piece_pos.y * 112.0 + streak * 5.0) * 0.5 + 0.5;
	float patina = surface_grain(piece_pos, piece_normal, vec2(15.0, 22.0));
	float relief = brass ? pores : mix(grain, pores, 0.38);
	NORMAL = grain_normal(normalize(NORMAL), VERTEX, relief, brass ? 0.0025 : 0.004);
	vec3 wood = pigment.rgb * mix(0.67, 1.18, mix(grain, streak, 0.56));
	vec3 metal = mix(pigment.rgb * 0.70, pigment.rgb, smoothstep(0.19, 0.82, patina));
	ALBEDO = brass ? metal : wood;
	METALLIC = brass ? 0.39 : 0.0;
	ROUGHNESS = brass ? mix(0.23, 0.56, pores) : mix(0.66, 0.94, relief);
	SPECULAR = brass ? 0.53 : 0.26;
}
