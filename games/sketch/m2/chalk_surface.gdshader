shader_type spatial;
render_mode unshaded;
// A drawn chalk bridge in Gemini's Chalk-Pop Craft style (art/gemini/ground/bridge.png): glowing cyan
// chalk planks on top, a dark ink cut edge on the sides. The brightest thing on screen.

uniform sampler2D planks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float width = 1.8;
uniform float glow = 1.16;
varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	if (local_normal.y > 0.5) {
		vec2 uv = vec2(local_pos.z / (width * 6.59), local_pos.x / width + 0.5);
		vec4 c = texture(planks, uv);
		vec3 rim = vec3(0.114, 0.141, 0.251);
		ALBEDO = mix(rim, c.rgb * glow, c.a);
	} else {
		ALBEDO = mix(vec3(0.114, 0.141, 0.251), vec3(0.0, 0.62, 0.72), 0.35);
	}
}
