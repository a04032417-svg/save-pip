shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 pigment : source_color = vec4(1.0);
uniform bool terrain = false;
varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 local_normal;

float hash21(vec2 p) {
	vec3 seed = fract(vec3(p.xyx) * 0.1031);
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

float painted_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 brush = world_pos.xz + vec2(world_pos.y * 0.43, world_pos.y * 0.77);
	float wash = painted_noise(brush * 0.48);
	float stipple = painted_noise(brush * vec2(12.0, 19.0));
	float grain = painted_noise(brush * vec2(5.1, 11.0));
	vec3 base = pigment.rgb * (terrain ? COLOR.rgb : vec3(1.0));
	base *= mix(vec3(0.73, 0.86, 0.92), vec3(1.11, 1.07, 0.94), wash);
	base *= 0.94 + 0.065 * stipple + 0.07 * grain;
	float worn = 0.0;
	if (terrain) {
		float strata = painted_noise(vec2(brush.x * 3.8, world_pos.y * 15.0 + brush.y * 0.22));
		base *= mix(0.84 + strata * 0.27, 1.0, smoothstep(0.3, 0.93, local_normal.y));
	} else {
		vec2 face = min(fract(UV), 1.0 - fract(UV));
		worn = (1.0 - smoothstep(0.012, 0.063, min(face.x, face.y))) * smoothstep(0.22, 0.77, grain);
		base *= mix(0.72, 1.07, smoothstep(-0.55, 0.53, local_pos.y));
	}
	ALBEDO = mix(base, base * 1.28 + vec3(0.028, 0.022, 0.014), worn * 0.53);
	ROUGHNESS = clamp(0.46 + 0.35 * grain - worn * 0.12, 0.40, 0.85);
	SPECULAR = 0.30;
}
