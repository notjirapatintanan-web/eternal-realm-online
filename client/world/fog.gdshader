shader_type canvas_item;
// G04 ground mist: slow drifting value noise in world (tile) space, a little
// denser towards the map edges so the town sits in a soft haze. Kept faint so
// the hand-painted ground stays readable.
uniform vec4 fog_color : source_color = vec4(0.78, 0.81, 0.77, 1.0);
uniform float alpha = 0.07;
uniform float edge_alpha = 0.16;
uniform float noise_scale = 0.0016;
uniform vec2 drift = vec2(0.012, 0.004);
uniform vec2 map_size = vec2(48.0, 48.0);
uniform vec2 half_tile = vec2(64.0, 32.0);

varying vec2 screen_pos;

void vertex() {
	screen_pos = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = screen_pos * noise_scale;
	float n = vnoise(p * 3.0 + TIME * drift * 10.0) * 0.6 + vnoise(p * 7.0 - TIME * drift * 16.0) * 0.4;
	// screen -> tile coordinates (2:1 iso)
	float wx = (screen_pos.x / half_tile.x + screen_pos.y / half_tile.y) * 0.5;
	float wy = (screen_pos.y / half_tile.y - screen_pos.x / half_tile.x) * 0.5;
	float d = min(min(wx, wy), min(map_size.x - wx, map_size.y - wy));
	float edge = 1.0 - smoothstep(-2.0, 5.0, d);
	float a = mix(alpha, edge_alpha, edge) * (0.55 + 0.9 * n);
	if (d < -6.0) { a = 0.0; }
	COLOR = vec4(fog_color.rgb, clamp(a, 0.0, 0.5));
}
