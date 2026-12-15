shader_type canvas_item;
// Placement ghost: the art mixed toward `tint` (green valid / red invalid) and lifted
// toward white so it stands out on grass and soil, see-through.

uniform vec4 tint : source_color = vec4(0.373, 0.722, 0.29, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float lift : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 1.0) = 0.75;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 tinted = mix(c.rgb, tint.rgb, strength);
	COLOR = vec4(mix(tinted, vec3(1.0), lift), c.a * opacity);
}
