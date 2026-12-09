#include "res://m2/material_grain.gdshaderinc"

uniform sampler2D shore_distance : filter_linear, repeat_disable;
uniform sampler2D waves_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 shore_bounds = vec4(-25.0, -11.0, 59.0, 22.0);
varying vec3 ocean_world;

void vertex() {
	ocean_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float shoreline(vec2 p) {
	vec2 uv = clamp((p - shore_bounds.xy) / shore_bounds.zw, 0.0, 1.0);
	vec2 nearest = shore_bounds.xy + uv * shore_bounds.zw;
	return min(7.0, texture(shore_distance, uv).r * 7.0 + distance(p, nearest));
}

vec3 swell(vec2 p) {
	vec3 a = texture(waves_normal, p * 0.105 + vec2(TIME * 0.029, -TIME * 0.017)).rgb * 2.0 - 1.0;
	vec3 b = texture(waves_normal, p.yx * 0.19 + vec2(-TIME * 0.018, TIME * 0.033)).rgb * 2.0 - 1.0;
	return normalize(vec3((a.x + b.y) * 0.25, 1.0, (a.y + b.x) * 0.25));
}

float foam_coverage(vec2 p, float shore, float depth) {
	vec2 flow = p + vec2(TIME * 0.20, -TIME * 0.13);
	float patches = grain_noise(flow * 1.85);
	float lace = grain_noise((flow + vec2(patches * 0.35)) * 8.0);
	float flecks = grain_noise(flow * 19.0);
	float waterline = shore + (patches - 0.50) * 0.48;
	float crest = exp(-4.25 * abs(waterline - 0.27 - 0.12 * sin(TIME * 1.65 + p.x * 1.2)));
	float wash = (1.0 - smoothstep(0.17, 0.94, waterline)) * 0.52;
	float breakup = smoothstep(0.39, 0.69, patches * 0.45 + lace * 0.40 + flecks * 0.15);
	float depth_fade = 1.0 - smoothstep(0.12, 1.25, depth);
	return (crest * 0.88 + wash) * breakup * depth_fade;
}

vec3 sea_color(vec2 p, float shore, vec3 n, vec3 eye) {
	float patches = grain_noise(p * 0.48);
	float shallows = (1.0 - smoothstep(0.0, 4.5, shore + patches * 0.80)) * 0.56;
	vec3 color = mix(vec3(0.019, 0.14, 0.235), vec3(0.048, 0.29, 0.25), shallows);
	float fresnel = pow(1.0 - max(0.0, dot(eye, n)), 4.0);
	return mix(color, vec3(0.19, 0.36, 0.55), fresnel * 0.69);
}
