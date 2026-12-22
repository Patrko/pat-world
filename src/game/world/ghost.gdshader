shader_type canvas_item;
// Placement ghost: the art recoloured to `tint` (green valid / red invalid) with its own
// light and dark tones kept, see-through. Unshaded: neither the night tint nor the
// lights change it, so it reads the same at noon and at midnight. The art's INK outline
// (and its baked INK shadow) stays dark, so the shape stands out on any ground.
render_mode unshaded;

uniform vec4 tint : source_color = vec4(0.373, 0.722, 0.29, 1.0);
// Fill brightness of the art's darkest and lightest tones, as a factor on `tint`; above
// 1 it goes toward white.
uniform float tone_low : hint_range(0.0, 2.0) = 0.7;
uniform float tone_high : hint_range(0.0, 2.0) = 1.75;
uniform float opacity : hint_range(0.0, 1.0) = 0.95;
// Outline = luminance below this (PlacementGhost.INK_LUMINANCE, LUMA).
uniform float ink_luminance : hint_range(0.0, 1.0) = 0.14;
uniform vec3 luma = vec3(0.299, 0.587, 0.114);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, luma);
	if (lum < ink_luminance) {
		COLOR = c;
	} else {
		float tone = mix(tone_low, tone_high, lum);
		vec3 fill = tint.rgb * min(tone, 1.0);
		COLOR = vec4(mix(fill, vec3(1.0), max(tone - 1.0, 0.0)), c.a * opacity);
	}
}
