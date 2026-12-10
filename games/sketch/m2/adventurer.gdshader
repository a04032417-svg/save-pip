shader_type spatial;

#include "res://m2/material_grain.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest, hint_default_white;
uniform vec4 base_color : source_color = vec4(1.0);
uniform bool navy_armor = false;
// SS-M4 wardrobe: an earned trim recolours the rim light; alpha 0 keeps the default rim.
uniform vec4 trim_color : source_color = vec4(0.0);
varying vec3 model_pos;
varying vec3 model_normal;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
}

void fragment() {
	vec3 pigment = texture(palette, UV).rgb * base_color.rgb;
	float metal = 0.0;
	if (navy_armor) {
		metal = smoothstep(0.025, 0.085, pigment.b - pigment.r)
			* (1.0 - smoothstep(0.11, 0.27, abs(pigment.r - pigment.g)));
		pigment = mix(pigment, pigment * vec3(0.34, 0.59, 0.84) + vec3(0.008, 0.037, 0.077), metal * 0.76);
	}
	float warp = surface_grain(model_pos, model_normal, vec2(36.0, 58.0));
	float weave = surface_grain(model_pos, model_normal, vec2(63.0, 26.0));
	float scuff = surface_grain(model_pos, model_normal, vec2(9.0, 27.0));
	// SS-M5.3 clarity: the cloth weave fades with distance so far characters read as clean shapes.
	float near = 1.0 - smoothstep(9.0, 26.0, length(VERTEX));
	warp = mix(0.5, warp, near);
	weave = mix(0.5, weave, near);
	scuff = mix(0.5, scuff, near);
	float rough_fiber = 0.58 * warp + 0.42 * weave;
	float hammered = mix(warp, scuff, 0.53);
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float fresnel = pow(1.0 - facing, 2.0);
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float backlight = smoothstep(-0.65, 0.65, dot(world_normal, normalize(vec3(-0.5, 0.56, -0.38))));
	vec3 rim_tint = mix(vec3(0.39, 0.60, 0.85), vec3(1.0, 0.78, 0.46), backlight);
	rim_tint = mix(rim_tint, trim_color.rgb * 1.25, trim_color.a);
	EMISSION = rim_tint * fresnel * mix(0.34, 0.95, backlight); // slightly stronger silhouette (clarity)

	NORMAL = grain_normal(normalize(NORMAL), VERTEX, mix(rough_fiber, hammered, metal), mix(0.0035, 0.005, metal));
	ALBEDO = pigment * mix(0.80, 1.16, mix(rough_fiber, scuff, metal));
	METALLIC = metal * 0.48;
	ROUGHNESS = mix(mix(0.70, 0.97, rough_fiber), mix(0.24, 0.59, scuff), metal);
	SPECULAR = mix(0.24, 0.5, metal);
}
