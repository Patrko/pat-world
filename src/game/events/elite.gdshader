shader_type canvas_item;
// The body of an elite enemy (EliteLooks): its colours pulled toward `tint`, the dark outline
// left alone. With `size` above 1 the sprite is drawn that much bigger in new whole pixels:
// each one takes its colour from the picture smoothed by the scale2x rule, so edges and
// outlines stay even instead of growing uneven blocks. `cell` = one frame of the sheet.

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float size = 1.0;
uniform vec2 cell = vec2(16.0, 24.0);

varying vec4 paint;

void vertex() {
	paint = COLOR;
}

vec4 pick(sampler2D tex, vec2 corner, vec2 at, vec2 texel) {
	if (at.x < 0.0 || at.y < 0.0 || at.x >= cell.x || at.y >= cell.y) {
		return vec4(0.0);
	}
	return textureLod(tex, (corner + floor(at) + 0.5) * texel, 0.0);
}

bool same(vec4 a, vec4 b) {
	return dot(abs(a - b), vec4(1.0)) < 0.02;
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 corner = floor(pixel / cell) * cell;
	vec2 at = pixel - corner;
	vec4 c;
	if (size > 1.0) {
		at = (floor(at * size) + 0.5) / size;
		c = pick(TEXTURE, corner, at, TEXTURE_PIXEL_SIZE);
		vec2 part = fract(at);
		vec2 way = vec2(part.x < 0.5 ? -1.0 : 1.0, part.y < 0.5 ? -1.0 : 1.0);
		vec4 near_x = pick(TEXTURE, corner, at + vec2(way.x, 0.0), TEXTURE_PIXEL_SIZE);
		vec4 near_y = pick(TEXTURE, corner, at + vec2(0.0, way.y), TEXTURE_PIXEL_SIZE);
		vec4 far_x = pick(TEXTURE, corner, at - vec2(way.x, 0.0), TEXTURE_PIXEL_SIZE);
		vec4 far_y = pick(TEXTURE, corner, at - vec2(0.0, way.y), TEXTURE_PIXEL_SIZE);
		if (same(near_x, near_y) && !same(near_x, far_y) && !same(near_y, far_x)) {
			c = near_x;
		}
	} else {
		c = textureLod(TEXTURE, UV, 0.0);
	}
	float light = max(c.r, max(c.g, c.b));
	if (light > 0.24) {
		float tone = dot(c.rgb, vec3(0.3, 0.55, 0.15));
		vec3 toned = tint.rgb * (0.35 + tone * 0.85) + vec3(max(tone - 0.75, 0.0));
		c.rgb = mix(c.rgb, clamp(toned, 0.0, 1.0), tint.a);
	}
	COLOR = c * paint;
}
