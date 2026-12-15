shader_type canvas_item;
// Hit flash for AnimatedCharacter: tints every drawn pixel toward flash_color.rgb by
// flash_color.a (1 = solid colour). The sprite's own alpha and the node's modulate
// (fading) are kept; the texture is never changed.

uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	// COLOR arrives as the texture colour multiplied by the vertex colour (modulate).
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash_color.a);
}
