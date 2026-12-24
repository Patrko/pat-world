shader_type canvas_item;
// Fog (FogLayer): the two seamless pictures of fx/fog drift over the world at their own speed.
// Around `clear_at` (the player) it thins out in steps.

uniform vec2 drift_low = vec2(0.0);
uniform vec2 drift_high = vec2(0.0);
uniform float strength = 1.0;
uniform vec2 clear_at = vec2(0.0);
uniform vec2 world_origin = vec2(0.0);
uniform float world_per_pixel = 1.0;
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform float mask_size = 48.0;
uniform float inside = 0.0;

const float CELL = 128.0;
const float CLEAR_FROM = 34.0;
const float CLEAR_TO = 118.0;
const float STEPS = 7.0;
const float LEAST = 0.22;

varying vec2 pixel;

void vertex() {
	pixel = VERTEX;
}

vec4 cell_at(sampler2D tex, vec2 at, float frame) {
	vec2 p = floor(mod(at, CELL)) + 0.5;
	return texture(tex, vec2((p.x + frame * CELL) / (CELL * 2.0), p.y / CELL));
}

void fragment() {
	vec2 at = floor(pixel);
	vec2 world = world_origin + (at + 0.5) * world_per_pixel;
	vec4 low = cell_at(TEXTURE, at + drift_low, 0.0);
	vec4 high = cell_at(TEXTURE, at + drift_high, 1.0);
	float a = 1.0 - (1.0 - low.a) * (1.0 - high.a);
	vec3 rgb = mix(low.rgb, high.rgb, a > 0.0 ? high.a / max(low.a + high.a, 0.001) : 0.0);
	vec2 off = (world - clear_at) * vec2(1.0, 1.25);
	float dither = fract((at.x + at.y * 2.0) * 0.25) * 0.8;
	float open = clamp((length(off) - CLEAR_FROM) / (CLEAR_TO - CLEAR_FROM), 0.0, 1.0);
	open = floor(open * STEPS + dither) / STEPS;
	a *= strength * mix(LEAST, 1.0, min(open, 1.0));
	if (inside > 0.0) {
		a *= 1.0 - inside * texture(mask, (world / 16.0 - mask_origin) / mask_size).r;
	}
	COLOR = vec4(rgb, a);
}
