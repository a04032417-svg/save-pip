float grain_hash(vec2 p) {
	vec3 seed = fract(vec3(p.xyx) * 0.1031);
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

// Visual identity: how much of the speckle grain shows (1 = as before, 0 = flat colour fields).
global uniform float sketch_grain;

float grain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = mix(mix(grain_hash(i), grain_hash(i + vec2(1, 0)), f.x),
		mix(grain_hash(i + vec2(0, 1)), grain_hash(i + vec2(1)), f.x), f.y);
	return mix(0.5, n, sketch_grain);
}

float surface_grain(vec3 p, vec3 normal, vec2 scale) {
	vec3 weights = pow(abs(normalize(normal)), vec3(4.0));
	weights /= max(dot(weights, vec3(1.0)), 0.001);
	return dot(weights, vec3(grain_noise(p.zy * scale), grain_noise(p.xz * scale), grain_noise(p.xy * scale)));
}

vec3 grain_normal(vec3 normal, vec3 view_position, float height, float strength) {
	vec3 dx = dFdx(view_position);
	vec3 dy = dFdy(view_position);
	vec3 sx = cross(dy, normal);
	vec3 sy = cross(normal, dx);
	float area = dot(dx, sx);
	vec3 slope = sign(area) * (dFdx(height) * sx + dFdy(height) * sy);
	return normalize(normal - strength * slope / max(abs(area), 0.00000001));
}
