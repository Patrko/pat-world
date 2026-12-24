shader_type canvas_item;
// Raindrops that hit the ground (SplashLayer): every instance shows the splash once, then the
// next one somewhere else. The places are fixed in the world while the camera moves.
// INSTANCE_CUSTOM: -, place in the order they come (< density = there), -, start time.

uniform vec2 region = vec2(512.0, 304.0);
uniform vec2 region_origin = vec2(0.0);
uniform float density = 1.0;
uniform float alpha = 1.0;
uniform float clock = 0.0;
uniform float frames = 4.0;
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform float mask_size = 48.0;
uniform float inside = 0.0;

const float ROUNDS = 64.0;

varying vec2 world;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float t = clock + INSTANCE_CUSTOM.w;
	float n = mod(floor(t), ROUNDS) * 5.0;
	vec2 seed = vec2(float(INSTANCE_ID) + 1.0, n);
	vec2 at = vec2(hash(seed + 11.0), hash(seed + 57.0)) * region;
	vec2 place = floor(region_origin + mod(at - region_origin, region));
	VERTEX += place;
	if (INSTANCE_CUSTOM.y >= density) {
		VERTEX = vec2(-100000.0);
	}
	UV.x = (UV.x + floor(fract(t) * frames)) / frames;
	world = place;
}

void fragment() {
	COLOR.a *= alpha;
	if (inside > 0.0) {
		COLOR.a *= 1.0 - inside * texture(mask, (world / 16.0 - mask_origin) / mask_size).r;
	}
}
