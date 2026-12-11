// PLACEHOLDER ground for the Phase 01 test scene. Procedural mottled earth so the
// character can be judged against a muted, non-flat backdrop. Not final art:
// the final environment must be hand-painted (master spec section 22).
shader_type canvas_item;

uniform vec4 soil : source_color = vec4(0.25, 0.21, 0.16, 1.0);
uniform vec4 moss : source_color = vec4(0.22, 0.25, 0.16, 1.0);
uniform vec4 dust : source_color = vec4(0.36, 0.30, 0.22, 1.0);
uniform float tile_w = 128.0;
uniform float tile_h = 64.0;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.35;

varying vec2 px;

void vertex() {
	px = VERTEX;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	// Squash noise vertically so blotches lie on the ground plane.
	vec2 g = vec2(px.x, px.y * 2.0);
	float n1 = fbm(g * 0.004);
	float n2 = fbm(g * 0.02 + 11.0);
	vec3 col = mix(soil.rgb, moss.rgb, smoothstep(0.38, 0.62, n1));
	col = mix(col, dust.rgb, smoothstep(0.55, 0.78, n2) * 0.55);
	col *= 0.86 + 0.28 * fbm(g * 0.08 + 3.0);
	vec2 w = vec2(px.x / tile_w + px.y / tile_h, px.y / tile_h - px.x / tile_w);
	vec2 d = abs(fract(w) - 0.5);
	float line = smoothstep(0.475, 0.5, max(d.x, d.y));
	col = mix(col, col * 0.62, line * grid_strength);
	COLOR = vec4(col, 1.0);
}
