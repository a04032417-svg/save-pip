shader_type spatial;
render_mode cull_disabled, unshaded;
// Chalk-Pop Craft ground (art/ART_BIBLE.md): Gemini's painted grass on top, its papercraft cliff band on
// the sides, its sand on paths. Flat painted look; a soft fixed light keeps the island's form readable.

uniform vec4 pigment : source_color = vec4(1.0);
uniform bool terrain = false;
uniform bool path = false;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_tile = 4.0;
uniform float cliff_height = 2.46;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 col;
	if (path) {
		float edge = min(UV.x, 1.0 - UV.x);
		if (edge < 0.12 + 0.08 * h(floor(world_pos.xz * 6.0))) {
			discard;
		}
		col = texture(sand, world_pos.xz / 3.0).rgb;
		col = mix(col * 0.78, col, smoothstep(0.12, 0.3, edge)); // darker worn rim
	} else if (!terrain) {
		col = pigment.rgb;
	} else if (n.y > 0.55) {
		col = texture(grass, world_pos.xz / grass_tile).rgb;
		col *= mix(vec3(0.92), vec3(1.04), COLOR.g); // keeps a hint of the island's own patchwork
	} else {
		float v = clamp(-world_pos.y / cliff_height, 0.0, 1.0);
		float along = abs(n.x) > abs(n.z) ? world_pos.z : world_pos.x;
		col = texture(cliff, vec2(along / (cliff_height * 5.26), v)).rgb;
	}
	float light = 0.82 + 0.22 * clamp(dot(n, normalize(vec3(-0.45, 0.8, 0.4))), 0.0, 1.0);
	ALBEDO = col * light;
}
