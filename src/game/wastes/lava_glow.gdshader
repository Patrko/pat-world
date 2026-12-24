shader_type canvas_item;
// The orange light of lava on the ground around it (WastesAmbience): a picture of one texel
// per tile with the nearness of lava, drawn over the whole map in world pixels. It fades
// outwards in dithered steps; `growth` (the darkness) lets it reach further and shine more.
render_mode unshaded;

uniform vec2 map_size = vec2(1.0); // px
uniform float growth : hint_range(0.0, 1.0) = 0.0;
uniform vec4 near_color : source_color = vec4(1.0, 0.54, 0.12, 1.0);
uniform vec4 far_color : source_color = vec4(0.66, 0.16, 0.11, 1.0);

float bayer(vec2 p) {
	ivec2 i = ivec2(p) & ivec2(3);
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	vec2 pixel = floor(UV * map_size);
	float c = texture(TEXTURE, (pixel + 0.5) / map_size).r;
	float light = clamp((c - (0.62 - 0.55 * growth)) * 1.6, 0.0, 1.0);
	float step_now = floor(light * 4.0 + bayer(pixel)) / 4.0;
	COLOR = vec4(mix(far_color.rgb, near_color.rgb, step_now), step_now * (0.22 + 0.3 * growth));
}
