shader_type canvas_item;
// G04 wind: shears the top of a vegetation sprite sideways; the ground pivot
// (local y = 0) never moves, so collision/depth stay exact. amp is in sprite
// pixels; top_y is the sprite's top edge in local space (negative).
uniform float amp = 3.0;
uniform float speed = 1.0;
uniform float phase = 0.0;
uniform float top_y = -100.0;

void vertex() {
	float w = clamp(VERTEX.y / top_y, 0.0, 1.0);
	w = w * w;
	float s = sin(TIME * speed + phase) * 0.75 + sin(TIME * speed * 2.31 + phase * 1.7) * 0.25;
	VERTEX.x += s * amp * w;
}
