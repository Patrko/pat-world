shader_type canvas_item;
// Damage on a structure: draws one 16x16 frame of a crack sheet over the bottom centre of
// the sprite's own frame, only where the sprite itself has pixels. Works on the texture's
// whole pixels, so it follows the sprite through every shake and squash.

uniform sampler2D cracks : filter_nearest, repeat_disable;
// Column of the crack sheet.
uniform int crack_frame = 0;
// Columns of the sprite's own sheet (Sprite2D.hframes).
uniform int columns = 1;

const int CELL = 16;

void fragment() {
	ivec2 sheet = textureSize(TEXTURE, 0);
	ivec2 cell = ivec2(sheet.x / max(columns, 1), sheet.y);
	ivec2 at = ivec2(floor(UV * vec2(sheet)));
	at.x = at.x % max(cell.x, 1);
	ivec2 from = at - ivec2((cell.x - CELL) / 2, cell.y - CELL);
	if (from.x >= 0 && from.x < CELL && from.y >= 0 && from.y < CELL) {
		vec4 crack = texelFetch(cracks, ivec2(crack_frame * CELL + from.x, from.y), 0);
		COLOR.rgb = mix(COLOR.rgb, crack.rgb, crack.a * step(0.5, COLOR.a));
	}
}
