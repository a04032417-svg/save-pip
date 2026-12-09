shader_type spatial;
// two ground textures, each sampled at two scales and blended by large-scale noise, so the tiling never repeats visibly
uniform sampler2D alb_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : filter_linear, repeat_enable;
uniform float scale_a = 0.35;
uniform float scale_b = 0.3;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float m = texture(macro, wp.xz * 0.012).r;
	float m2 = texture(macro, wp.xz * 0.05 + 0.31).r;
	vec2 ua = wp.xz * scale_a, ua2 = wp.xz * scale_a * 0.27 + vec2(0.37, 0.71);
	vec2 ub = wp.xz * scale_b;
	vec3 a = mix(texture(alb_a, ua).rgb, texture(alb_a, ua2).rgb, 0.45);
	vec3 b = texture(alb_b, ub).rgb;
	float k = smoothstep(0.45, 0.7, m);
	ALBEDO = mix(a, b, k) * mix(0.82, 1.08, m2);
	NORMAL_MAP = mix(texture(nrm_a, ua).rgb, texture(nrm_b, ub).rgb, k);
	ROUGHNESS = 0.92;
}
