shader_type spatial;
render_mode unshaded, cull_disabled;
// Chalk-Pop Craft sea: Gemini's navy ocean with chalk ripples, drifting, and a chalk-white foam ring
// that hugs every shore (the old shore distance field).

uniform sampler2D ocean : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shore_distance : filter_linear;
uniform vec4 shore_bounds = vec4(-45.0, -30.0, 99.0, 59.0);
uniform sampler2D waves_normal : hint_normal; // unused, kept so ocean.gd can set it
uniform float tile = 9.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / tile;
	vec3 sea = texture(ocean, p + vec2(TIME * 0.012, TIME * 0.006)).rgb;
	// SS-N26 (owner's negatives #26, Gemini): the second layer is turned ~37 degrees at an uneven scale and
	// blended half and half, so the tile grid no longer lines up into a visible repeat.
	mat2 turn = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799));
	vec3 slow = texture(ocean, turn * p * 0.37 - vec2(TIME * 0.007, -TIME * 0.004)).rgb;
	vec3 col = mix(sea, slow, 0.5);
	vec2 suv = (world_pos.xz - shore_bounds.xy) / shore_bounds.zw;
	float d = 1.0;
	if (suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0) {
		d = texture(shore_distance, suv).r;
	}
	float wobble = 0.03 * sin(TIME * 1.6 + world_pos.x * 0.7 + world_pos.z * 0.5);
	float ring = smoothstep(0.1 + wobble, 0.06 + wobble, d) + 0.6 * smoothstep(0.03, 0.0, abs(d - 0.2 - wobble));
	float halo = smoothstep(0.42, 0.15, d) * 0.3;
	col = mix(col, vec3(0.22, 0.55, 0.72), halo);
	col = mix(col, vec3(1.0, 0.97, 0.9), ring);
	float far = smoothstep(25.0, 90.0, length(world_pos.xz - CAMERA_POSITION_WORLD.xz));
	col = mix(col, vec3(0.114, 0.141, 0.251) * 1.25, far * 0.7); // navy #1D2440 toward the horizon
	ALBEDO = col;
}
