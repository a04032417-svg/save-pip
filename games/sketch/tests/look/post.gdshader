shader_type canvas_item;
// Visual identity mockups: one full-screen pass over the 3D picture (the HUD draws above it).
// style 0 = chalk storybook, 1 = paper craft, 2 = clean toon.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform int style = 0;
uniform vec3 ink = vec3(0.16, 0.13, 0.22);

float hash(vec2 p) {
	vec3 s = fract(vec3(p.xyx) * 0.1031);
	s += dot(s, s.yzx + 33.33);
	return fract((s.x + s.y) * s.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 tap(vec2 uv) {
	return textureLod(screen, uv, 0.0).rgb;
}

float edge_at(vec2 uv, vec2 px, float spread) {
	vec2 o = px * spread;
	vec3 a = tap(uv + vec2(-o.x, -o.y)); vec3 b = tap(uv + vec2(0.0, -o.y)); vec3 c = tap(uv + vec2(o.x, -o.y));
	vec3 d = tap(uv + vec2(-o.x, 0.0)); vec3 f = tap(uv + vec2(o.x, 0.0));
	vec3 g = tap(uv + vec2(-o.x, o.y)); vec3 h = tap(uv + vec2(0.0, o.y)); vec3 i = tap(uv + vec2(o.x, o.y));
	vec3 gx = -a - 2.0 * d - g + c + 2.0 * f + i;
	vec3 gy = -a - 2.0 * b - c + g + 2.0 * h + i;
	return length(gx) + length(gy);
}

vec3 saturate_by(vec3 c, float amount) {
	float l = luma(c);
	return mix(vec3(l), c, amount);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = tap(uv);
	float l = luma(c);
	vec2 fc = FRAGCOORD.xy;
	if (style == 0) {
		// Chalk storybook: soft pastel fields, ink outlines, chalk hatching in the shade, paper tooth.
		vec3 blur = (tap(uv + px * vec2(2, 0)) + tap(uv - px * vec2(2, 0)) + tap(uv + px * vec2(0, 2)) + tap(uv - px * vec2(0, 2))) * 0.25;
		c = mix(c, blur, 0.55);
		c = saturate_by(c, 0.9);
		c = c * 0.84 + vec3(0.11, 0.105, 0.10);
		float bands = floor(luma(c) * 5.0 + 0.5) / 5.0;
		c *= mix(1.0, bands / max(luma(c), 0.01), 0.35);
		float shade = 1.0 - smoothstep(0.16, 0.34, l);
		float hatch = smoothstep(0.55, 0.75, fract((fc.x - fc.y) * 0.16 + noise(fc * 0.05) * 0.6));
		c = mix(c, c * 0.8 + vec3(0.02, 0.0, 0.05), hatch * shade * 0.5);
		float e = smoothstep(0.55, 1.15, edge_at(uv, px, 1.3));
		e *= 0.65 + 0.35 * noise(fc * 0.35);
		c = mix(c, ink, e * 0.82);
		float tooth = noise(fc * 0.9) * 0.6 + noise(fc * 0.21) * 0.4;
		c *= 0.93 + tooth * 0.12;
		vec2 v = uv - 0.5;
		c *= 1.0 - dot(v, v) * 0.45;
	} else if (style == 1) {
		// Paper craft: flat card colours, a white cut edge with a soft shadow under it, paper fibres.
		vec3 blur = (tap(uv + px * vec2(3, 0)) + tap(uv - px * vec2(3, 0)) + tap(uv + px * vec2(0, 3)) + tap(uv - px * vec2(0, 3))) * 0.25;
		c = mix(c, blur, 0.7);
		c = saturate_by(c, 0.95) * 0.9 + vec3(0.09, 0.07, 0.04);
		float lit = luma(c);
		c = mix(c, c / max(lit, 0.02) * (floor(lit * 5.0 + 0.5) / 5.0), 0.5);
		float e = smoothstep(0.9, 1.5, edge_at(uv, px, 2.2));
		float under = smoothstep(0.9, 1.5, edge_at(uv - px * vec2(3.0, -4.0), px, 2.2));
		c = mix(c, c * 0.62, under * 0.55 * (1.0 - e));
		c = mix(c, vec3(0.99, 0.97, 0.92), e * 0.9);
		float fibre = noise(vec2(fc.x * 0.08, fc.y * 0.9)) * 0.5 + noise(fc * 0.6) * 0.5;
		c *= 0.92 + fibre * 0.14;
		c = mix(c, c * vec3(1.04, 1.0, 0.92), 0.6);
	} else {
		// Clean toon: punchy colour, two light steps, thick black outlines.
		c = saturate_by(c, 1.15);
		float lit = luma(c);
		float step2 = lit < 0.33 ? 0.62 : (lit < 0.62 ? 0.86 : 1.06);
		c = c / max(lit, 0.02) * mix(lit, step2 * 0.6, 0.55);
		float e = smoothstep(0.45, 0.85, edge_at(uv, px, 2.0));
		c = mix(c, vec3(0.05, 0.04, 0.08), e);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
