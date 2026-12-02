shader_type canvas_item;

uniform float hole = 0.3;
uniform float shade = 0.92;

void fragment() {
	vec2 point = UV - vec2(0.5);
	point.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float distance = length(point);
	float outside = smoothstep(hole, hole + 0.01, distance);
	float ring = smoothstep(hole - 0.014, hole - 0.004, distance);
	ring *= 1.0 - smoothstep(hole + 0.002, hole + 0.014, distance);
	COLOR = vec4(0.01, 0.012, 0.014, outside * shade + ring);
}
