shader_type canvas_item;
// The rim of the screen in the heat (HeatEdge): warm pixels that get denser towards the
// edge, dithered, in LEVELS steps of `level`.
render_mode unshaded;

uniform float level : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.1, 1.0);

float bayer(vec2 p) {
	ivec2 i = ivec2(p) & ivec2(3);
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 pixel = floor(SCREEN_UV * size);
	vec2 off = min(pixel, size - 1.0 - pixel);
	float depth = 34.0 * level;
	float near = max(1.0 - off.x / max(depth, 1.0), 1.0 - off.y / max(depth * 0.7, 1.0));
	float band = floor(clamp(near, 0.0, 1.0) * 3.0 + bayer(pixel)) / 3.0;
	COLOR = vec4(tint.rgb, level > 0.0 ? band * 0.42 : 0.0);
}
