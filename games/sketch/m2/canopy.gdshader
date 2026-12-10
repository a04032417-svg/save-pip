shader_type spatial;
render_mode diffuse_burley;

#include "res://m2/material_grain.gdshaderinc"

varying vec3 leaf_pos;
varying vec3 leaf_normal;
varying vec3 world_pos;

// SS-F6 (owner list #28): crowns between the camera and the local player are dithered away (a clean
// screen-door cutout, no blending seams on WebGL2), so the player is never lost behind leaves.
global uniform vec3 occlusion_target;
global uniform float occlusion_on;

float bayer2(vec2 a) {
	a = floor(a);
	return fract(a.x / 2.0 + a.y * a.y * 0.75);
}

float bayer4(vec2 a) {
	return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void vertex() {
	leaf_pos = VERTEX;
	leaf_normal = NORMAL;
	float breeze = sin(TIME * 1.2 + MODEL_MATRIX[3].x + VERTEX.y * 1.8);
	VERTEX.x += breeze * max(0.0, VERTEX.y + 0.12) * 0.045;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (occlusion_on > 0.5) {
		vec3 cam = CAMERA_POSITION_WORLD;
		vec3 seg = occlusion_target - cam;
		float len = length(seg);
		vec3 dir = seg / max(len, 0.001);
		float t = dot(world_pos - cam, dir);
		if (t > 0.0 && t < len - 0.3) {
			float radius = mix(0.5, 1.9, clamp(t / len, 0.0, 1.0));
			float d = length(world_pos - (cam + dir * t));
			// Fully open in the middle, thinning out toward the edge of the tunnel.
			float keep = smoothstep(radius * 0.55, radius, d);
			if (bayer4(FRAGCOORD.xy) >= keep * 0.85 + 0.15 * step(radius, d)) {
				discard;
			}
		}
	}
	float leaflets = surface_grain(leaf_pos, leaf_normal, vec2(9.0, 14.0));
	float veins = surface_grain(leaf_pos, leaf_normal, vec2(26.0, 43.0));
	float cuticle = mix(leaflets, veins, 0.55);
	NORMAL = grain_normal(normalize(NORMAL), VERTEX, leaflets + veins * 0.36, 0.022);
	ALBEDO = pow(COLOR.rgb, vec3(1.55)) * mix(0.65, 1.31, smoothstep(0.16, 0.84, leaflets));
	ROUGHNESS = mix(0.42, 0.88, cuticle);
	SPECULAR = 0.31;
	BACKLIGHT = ALBEDO * 0.10;
}
