#include "res://m2/material_grain.gdshaderinc"

uniform sampler2D shore_distance : filter_linear, repeat_disable;
uniform sampler2D waves_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 shore_bounds = vec4(-45.0, -30.0, 99.0, 59.0);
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
	vec2 tide = p + vec2(TIME * 0.14, -TIME * 0.09);
	float pulse = grain_noise(tide * 0.72);
	float ripples = grain_noise(tide * 2.35 + pulse * 0.38);
	float surge = sin(TIME * 1.3 + p.x * 0.56 + p.y * 0.62);
	float crest_center = 0.31 + (pulse - 0.5) * 0.42 + surge * 0.09;
	float crease = shore - crest_center;
	float feather = max(0.08, fwidth(shore));
	float width = mix(0.12, 0.28, ripples);
	float crest = 1.0 - smoothstep(width * 0.32, width + feather, abs(crease));
	float wash = 1.0 - smoothstep(0.05, 0.86 + pulse * 0.26, shore);
	float mask = mix(0.25, 0.91, smoothstep(0.18, 0.79, pulse * 0.73 + ripples * 0.27));
	float depth_fade = 1.0 - smoothstep(0.22, 1.42, depth);
	return (crest * 0.73 + wash * 0.27) * mask * depth_fade;
}

vec3 sea_color(vec2 p, float shore, vec3 n, vec3 eye) {
	float patches = grain_noise(p * 0.48);
	float shallows = (1.0 - smoothstep(0.0, 4.5, shore + patches * 0.80)) * 0.56;
	vec3 color = mix(vec3(0.019, 0.14, 0.235), vec3(0.048, 0.29, 0.25), shallows);
	float fresnel = pow(1.0 - max(0.0, dot(eye, n)), 4.0);
	return mix(color, vec3(0.19, 0.36, 0.55), fresnel * 0.69);
}
