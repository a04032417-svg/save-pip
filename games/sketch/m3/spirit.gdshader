shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Translucent chalk-spirit look for the bog ghost and the shield: soft body tint with a strong
// Fresnel rim so the silhouette separates from foliage and water (M3 visual gate: rim light).

uniform vec4 body_color : source_color = vec4(0.72, 0.95, 0.86, 0.55);
uniform vec4 rim_color : source_color = vec4(0.70, 1.0, 0.92, 1.0);
uniform float rim_power = 2.2;
uniform float rim_strength = 1.6;

void fragment() {
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float rim = pow(1.0 - facing, rim_power);
	ALBEDO = body_color.rgb;
	EMISSION = rim_color.rgb * rim * rim_strength + body_color.rgb * 0.18;
	ALPHA = clamp(body_color.a + rim * 0.45, 0.0, 1.0);
	ROUGHNESS = 0.6;
}
