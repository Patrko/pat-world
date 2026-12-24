shader_type canvas_item;
// The brightness setting (GameSettings): lifts or lowers the finished picture. A gamma
// curve instead of a factor, so black stays black, white stays white and the dark nights
// gain the most.
render_mode unshaded, blend_disabled;

uniform sampler2D picture : hint_screen_texture, filter_nearest, repeat_disable;
// 1.0 = as drawn.
uniform float brightness = 1.0;

void fragment() {
	COLOR = vec4(pow(texture(picture, SCREEN_UV).rgb, vec3(1.0 / brightness)), 1.0);
}
