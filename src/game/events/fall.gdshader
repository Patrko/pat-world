shader_type canvas_item;
render_mode unshaded;
// Rain, snow and ash (FallLayer): every piece is one instance of a MultiMesh and all of its
// motion is worked out here, so a frame costs the processor nothing but a few numbers.
// Positions are in whole pixels of the layer. A piece that left the area at the bottom comes
// in again at the top at another place.
// INSTANCE_CUSTOM: start height 0..1, place in the order they come (< density = there),
// kind (frame of the picture), phase of the sway.

uniform vec2 area = vec2(500.0, 290.0);
// Pixels each kind has moved; x within the area, y within area.y * ROUNDS.
uniform vec2 drift[4];
uniform float density = 1.0;
uniform float alpha = 1.0;
uniform float frames = 3.0;
uniform float clock = 0.0;
uniform float sway = 0.0;
// From pixels of the layer to the world.
uniform vec2 world_origin = vec2(0.0);
uniform float world_per_pixel = 1.0;
// Tiles where nothing falls (ShelterMask).
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform float mask_size = 48.0;
uniform float inside = 0.0;

const float ROUNDS = 64.0;
const float MARGIN = 12.0;

varying vec2 world;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	int kind = int(INSTANCE_CUSTOM.z * 4.0 + 0.25);
	float fallen = INSTANCE_CUSTOM.x * area.y + drift[kind].y;
	float round_now = floor(fallen / area.y);
	float y = fallen - round_now * area.y;
	float at = hash(vec2(float(INSTANCE_ID) + 1.0, mod(round_now, ROUNDS) * 7.0 + 3.0)) * area.x + drift[kind].x;
	at += sin(clock + INSTANCE_CUSTOM.w * 6.2832) * sway;
	vec2 place = floor(vec2(mod(at, area.x), y)) - MARGIN;
	VERTEX += place;
	if (INSTANCE_CUSTOM.y >= density) {
		VERTEX = vec2(-4000.0);
	}
	UV.x = (UV.x + float(kind)) / frames;
	world = world_origin + VERTEX * world_per_pixel;
}

void fragment() {
	COLOR.a *= alpha;
	if (inside > 0.0) {
		vec2 cell = (world / 16.0 - mask_origin) / mask_size;
		COLOR.a *= 1.0 - inside * texture(mask, cell).r;
	}
}
