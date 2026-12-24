shader_type canvas_item;
// Ground pool of a short light (FxLights): like glow.gdshader of the fires, whose texture it
// uses (red = the growth from which on a pixel is lit, green = shade of the band, alpha =
// strength), but in any colour, blue and violet too.
render_mode unshaded;

instance uniform float growth : hint_range(0.0, 1.0) = 1.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(tint.rgb * c.g, c.r <= growth ? c.a * tint.a : 0.0);
}
