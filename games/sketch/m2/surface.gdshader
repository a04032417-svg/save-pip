shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 pigment : source_color = vec4(1.0);
uniform bool terrain = false;
varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 local_normal;
varying vec3 world_normal;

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

float triplanar_grain(vec3 p, vec3 direction, vec2 scale) {
	vec3 weights = pow(abs(normalize(direction)), vec3(4.0));
	weights /= max(dot(weights, vec3(1.0)), 0.001);
	return dot(weights, vec3(
		painted_noise(p.zy * scale),
		painted_noise(p.xz * scale),
		painted_noise(p.xy * scale)
	));
}

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 brush = world_pos.xz + vec2(world_pos.y * 0.43, world_pos.y * 0.77);
	float wash = painted_noise(brush * 0.48);
	float stipple = triplanar_grain(world_pos, world_normal, vec2(23.0, 29.0));
	float grain = triplanar_grain(world_pos, world_normal, terrain ? vec2(4.5, 8.5) : vec2(5.0, 16.0));
	vec3 base = pigment.rgb * (terrain ? COLOR.rgb : vec3(1.0));
	base *= mix(vec3(0.73, 0.86, 0.92), vec3(1.11, 1.07, 0.94), wash);
	base *= mix(0.71, 1.19, smoothstep(0.16, 0.86, grain)) * mix(0.88, 1.13, stipple);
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
	ROUGHNESS = clamp(0.49 + 0.26 * grain + 0.18 * stipple - worn * 0.15, 0.43, 0.92);
	SPECULAR = 0.30;
}
