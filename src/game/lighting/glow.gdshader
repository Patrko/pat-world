shader_type canvas_item;
// Orange ground pool of a light source (LightLayer.make_glow_image()): mixes toward the
// sprite's modulate, neither tinted nor lit. The texture holds per pixel: red = the
// growth from which on it is lit, green = green factor, alpha = strength of the band.
// Raising `growth` from 0 to 1 spreads the pool from the flame outward with a dithered
// front, every lit pixel at full strength (a thin orange over grass reads olive).
render_mode unshaded;

instance uniform float growth : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// COLOR arrives as texture x modulate: red (the key) is replaced.
	COLOR = vec4(1.0, COLOR.g, COLOR.b, c.r <= growth ? COLOR.a : 0.0);
}
