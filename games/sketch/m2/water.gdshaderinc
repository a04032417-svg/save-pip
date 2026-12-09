uniform sampler2D shore_distance : filter_linear, repeat_disable;
uniform sampler2D waves_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 shore_bounds = vec4(-25.0, -11.0, 59.0, 22.0);
varying vec3 ocean_world;

void vertex() {
	ocean_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float shoreline(vec2 p) {
	vec2 uv = clamp((p - shore_bounds.xy) / shore_bounds.zw, 0.0, 1.0);
	return texture(shore_distance, uv).r * 7.0;
}

vec3 swell(vec2 p) {
	vec3 a = texture(waves_normal, p * 0.105 + vec2(TIME * 0.029, -TIME * 0.017)).rgb * 2.0 - 1.0;
	vec3 b = texture(waves_normal, p.yx * 0.19 + vec2(-TIME * 0.018, TIME * 0.033)).rgb * 2.0 - 1.0;
	return normalize(vec3((a.x + b.y) * 0.25, 1.0, (a.y + b.x) * 0.25));
}

vec3 sea_color(vec2 p, float shore, float depth, vec3 n, vec3 eye) {
	float wash = 0.5 + 0.5 * sin(p.x * 0.84 + p.y * 0.58 + sin(p.y * 0.75 + TIME * 0.58) + TIME * 0.72);
	float strip = shore + wash * 0.16;
	float foam = (1.0 - smoothstep(0.04, 0.22, abs(strip - 0.72)))
		* (0.58 + 0.42 * smoothstep(0.22, 0.81, wash));
	float second = (1.0 - smoothstep(0.05, 0.32, abs(strip - 1.12))) * 0.38 * wash;
	float shallow = 1.0 - smoothstep(0.42, 4.6, min(shore, depth * 1.42));
	vec3 color = mix(vec3(0.012, 0.13, 0.245), vec3(0.023, 0.44, 0.36), shallow);
	float fresnel = pow(1.0 - max(0.0, dot(eye, n)), 4.0);
	color = mix(color, vec3(0.19, 0.36, 0.55), fresnel * 0.69);
	float caustics = pow(max(0.0, sin(p.x * 5.8 + sin(p.y * 3.2 - TIME) * 1.9)
		* sin(p.y * 6.9 + sin(p.x * 2.8 + TIME) * 2.3)), 5.0);
	color += vec3(0.11, 0.19, 0.13) * caustics * shallow * wash * 0.54;
	return mix(color, vec3(0.61, 0.89, 0.78), clamp(foam + second, 0.0, 0.84));
}
