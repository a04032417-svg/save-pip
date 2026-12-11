shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://m2/material_grain.gdshaderinc"

uniform vec4 pigment : source_color = vec4(1.0);
uniform bool terrain = false;
uniform bool path = false;
varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 local_normal;
varying vec3 world_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 brush = world_pos.xz + vec2(world_pos.y * 0.43, world_pos.y * 0.77);
	float wash = grain_noise(brush * 0.48);
	if (path) {
		float grit = grain_noise(brush * 11.0);
		float erosion = mix(grain_noise(brush * 2.4), grit, 0.56);
		float edge = min(UV.x, 1.0 - UV.x);
		if (edge < 0.22 * erosion) {
			discard;
		}
	}
	// SS-M5.3 clarity: fine grain fades out with distance (it read as speckle and shimmer far away,
	// especially on WebGL2 without anti-aliasing); 0.5 is the neutral value of every grain term.
	float near = 1.0 - smoothstep(12.0, 34.0, length(VERTEX));
	float stipple = mix(0.5, surface_grain(world_pos, world_normal, vec2(23.0, 29.0)), near);
	float grain = mix(0.5, surface_grain(world_pos, world_normal, terrain ? vec2(4.5, 8.5) : vec2(5.0, 16.0)), 0.35 + 0.65 * near);
	vec3 base = pigment.rgb * (terrain ? COLOR.rgb : vec3(1.0));
	base *= mix(vec3(0.73, 0.86, 0.92), vec3(1.11, 1.07, 0.94), wash);
	base *= mix(0.71, 1.19, smoothstep(0.16, 0.86, grain)) * mix(0.88, 1.13, stipple);
	float worn = 0.0;
	if (terrain) {
		float strata = grain_noise(vec2(brush.x * 3.8, world_pos.y * 15.0 + brush.y * 0.22));
		base *= mix(0.84 + strata * 0.27, 1.0, smoothstep(0.3, 0.93, local_normal.y));
	} else {
		vec2 face = min(fract(UV), 1.0 - fract(UV));
		worn = (1.0 - smoothstep(0.012, 0.063, min(face.x, face.y))) * smoothstep(0.22, 0.77, grain);
		base *= mix(0.72, 1.07, smoothstep(-0.55, 0.53, local_pos.y));
	}
	NORMAL = grain_normal(normalize(NORMAL), VERTEX, stipple, 0.005 * near);
	ALBEDO = mix(base, base * 1.28 + vec3(0.028, 0.022, 0.014), worn * 0.53);
	ROUGHNESS = clamp(0.49 + 0.26 * grain + 0.18 * stipple - worn * 0.15, 0.43, 0.92);
	SPECULAR = 0.30;
}
