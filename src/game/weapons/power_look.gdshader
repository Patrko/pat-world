shader_type canvas_item;
// The body of a player with a strong effect (PowerLook). All in whole texture pixels.
// - hidden 1: only the dark outline is left, pale and see-through, the rest nearly gone;
// - shimmer_row >= 0: a slanted band of fire light that runs up the body;
// - edge_glow: the outline takes that colour by its alpha.

uniform float hidden : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_row = -1.0;
uniform float cell_height = 24.0;
uniform vec4 edge_glow : source_color = vec4(0.0);
uniform vec4 shimmer_color : source_color = vec4(1.0, 0.71, 0.24, 0.75);
uniform vec4 hidden_color : source_color = vec4(0.72, 0.9, 1.0, 0.35);

void fragment() {
	vec4 c = COLOR;
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	bool edge = c.a > 0.5 && max(c.r, max(c.g, c.b)) < 0.24;
	if (edge) {
		c.rgb = mix(c.rgb, edge_glow.rgb, edge_glow.a);
	}
	if (shimmer_row >= 0.0) {
		float row = mod(pixel.y, cell_height) + floor(mod(pixel.x, 16.0) * 0.5);
		float off = shimmer_row - row;
		if (off >= 0.0 && off < 3.0) {
			c.rgb = mix(c.rgb, shimmer_color.rgb, shimmer_color.a);
		}
	}
	if (hidden > 0.5) {
		c = edge ? vec4(hidden_color.rgb, hidden_color.a) : vec4(mix(c.rgb, hidden_color.rgb, 0.6), c.a * 0.1);
	}
	COLOR = c;
}
