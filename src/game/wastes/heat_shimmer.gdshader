shader_type canvas_item;
// Hot air over the ground around lava (WastesAmbience): whole rows of pixels that jump one
// pixel aside, a few times a second. No blur. Uses the same nearness picture as lava_glow.
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform vec2 map_size = vec2(1.0); // px
uniform float clock = 0.0; // steps

void fragment() {
	vec2 pixel = floor(UV * map_size);
	float c = texture(TEXTURE, (pixel + 0.5) / map_size).r;
	float wave = sin(pixel.y * 0.55 + clock * 1.9) + sin(pixel.y * 0.21 - clock * 1.1 + floor(pixel.x / 48.0) * 1.7);
	float jump = wave > 1.15 ? 1.0 : (wave < -1.15 ? -1.0 : 0.0);
	if (c < 0.35 || jump == 0.0) {
		discard;
	}
	COLOR = vec4(texture(screen, SCREEN_UV + vec2(jump * SCREEN_PIXEL_SIZE.x, 0.0)).rgb, 1.0);
}
