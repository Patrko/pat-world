shader_type canvas_item;
// The orange light of lava on the ground around it (WastesAmbience): a picture of one texel
// per tile with the nearness of lava, drawn over the whole map in world pixels. It fades
// softly outwards; `growth` (the darkness) lets it reach further and shine more.
render_mode unshaded;

uniform vec2 map_size = vec2(1.0); // px
uniform float growth : hint_range(0.0, 1.0) = 0.0;
uniform vec4 near_color : source_color = vec4(1.0, 0.54, 0.12, 1.0);
uniform vec4 far_color : source_color = vec4(0.66, 0.16, 0.11, 1.0);

void fragment() {
	vec2 pixel = floor(UV * map_size);
	float c = texture(TEXTURE, (pixel + 0.5) / map_size).r;
	float light = clamp((c - (0.62 - 0.55 * growth)) * 1.6, 0.0, 1.0);
	float soft = light * light * (3.0 - 2.0 * light);
	COLOR = vec4(mix(far_color.rgb, near_color.rgb, soft), soft * (0.22 + 0.3 * growth));
}
