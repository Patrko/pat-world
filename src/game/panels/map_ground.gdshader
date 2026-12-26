shader_type canvas_item;
// The ground of the map screen (MapView): a texel per tile with its terrain, drawn at `zoom`
// screen pixels per tile. Every pixel takes the terrain that weighs most around it, so coasts
// and borders are round instead of steps; raised ground has a darker lower edge, the sea a
// light rim along the shore and a few waves.
render_mode unshaded;

uniform sampler2D ground : filter_nearest; // terrain id in r
uniform sampler2D colors : filter_nearest; // a texel per id: row 0 its colour, row 1 its lower edge (a = 0: none)
uniform vec2 view_size = vec2(1.0);
uniform vec2 corner = vec2(0.0); // map pixel at the view's top left
uniform float zoom = 1.0;
uniform vec4 rim : source_color = vec4(0.36, 0.77, 0.96, 1.0);
uniform vec4 wave : source_color = vec4(0.16, 0.44, 0.82, 1.0);

const int WATER = 1; // ids up to here are water

int terrain_at(vec2 pixel) {
	vec2 at = (pixel + 0.5) / zoom;
	ivec2 tile = ivec2(floor(at));
	vec2 f = fract(at) - 0.5;
	ivec2 last = textureSize(ground, 0) - 1;
	vec3 wx = vec3(0.5 * (0.5 - f.x) * (0.5 - f.x), 0.75 - f.x * f.x, 0.5 * (0.5 + f.x) * (0.5 + f.x));
	vec3 wy = vec3(0.5 * (0.5 - f.y) * (0.5 - f.y), 0.75 - f.y * f.y, 0.5 * (0.5 + f.y) * (0.5 + f.y));
	float sums[16];
	for (int i = 0; i < 16; i++) {
		sums[i] = 0.0;
	}
	for (int y = 0; y < 3; y++) {
		for (int x = 0; x < 3; x++) {
			ivec2 near = clamp(tile + ivec2(x - 1, y - 1), ivec2(0), last);
			int id = int(texelFetch(ground, near, 0).r * 255.0 + 0.5) & 15;
			sums[id] += wx[x] * wy[y];
		}
	}
	int best = 0;
	for (int i = 1; i < 16; i++) {
		if (sums[i] > sums[best]) {
			best = i;
		}
	}
	return best;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 pixel = corner + floor(UV * view_size);
	int here = terrain_at(pixel);
	int below = terrain_at(pixel + vec2(0.0, 1.0));
	vec4 color = texelFetch(colors, ivec2(here, 0), 0);
	if (here <= WATER) {
		if (below > WATER || terrain_at(pixel - vec2(0.0, 1.0)) > WATER
				|| terrain_at(pixel + vec2(1.0, 0.0)) > WATER || terrain_at(pixel - vec2(1.0, 0.0)) > WATER) {
			color = rim;
		} else if (here == 0) {
			vec2 cell = floor(pixel / vec2(26.0, 13.0));
			vec2 in_cell = pixel - cell * vec2(26.0, 13.0);
			vec2 start = floor(vec2(hash(cell) * 18.0, hash(cell + 7.0) * 10.0));
			vec2 d = in_cell - start;
			bool top = d.y == 0.0 && d.x >= 1.0 && d.x <= 2.0;
			bool sides = d.y == 1.0 && (d.x == 0.0 || d.x == 3.0);
			if (hash(cell + 3.0) > 0.45 && (top || sides)) {
				color = wave;
			}
		}
	} else if (below != here) {
		vec4 edge = texelFetch(colors, ivec2(here, 1), 0);
		if (edge.a > 0.5 || below <= WATER) {
			color = edge;
		}
	}
	COLOR = vec4(color.rgb, 1.0);
}
