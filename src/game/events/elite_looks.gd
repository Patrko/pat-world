class_name EliteLooks
extends RefCounted
## How each power of an elite enemy looks (SPEC 11.7): the ring behind the body, the tint and
## the colour of its name. Materials are made once per look and shared. Static only.

const SHADER: Shader = preload("res://src/game/events/elite.gdshader")
## A giant is drawn this much bigger: next to Elites.GIANT_SIZE, and every cell size of the
## sheets (16, 24, 32) stays in whole pixels.
const GIANT_DRAWN: float = 1.625
## Bodies drawn wider than this get the big ring.
const BIG_FROM_PX: float = 23.0
## Power -> [tint of the body, its strength, colour of the name].
const COLORS: Dictionary[StringName, Array] = {
	Elites.GIANT: [Color("5fd27a"), 0.3, Color("96e650")],
	Elites.SWIFT: [Color("6fd0ff"), 0.4, Color("a8e6ff")],
	Elites.BURNING: [Color("ff6a1f"), 0.5, Color("ffa62b")],
	Elites.FROZEN: [Color("7ab8ff"), 0.6, Color("9ad0ff")],
	Elites.VAMPIRE: [Color("d02a4a"), 0.5, Color("ff8fa8")],
	Elites.EXPLOSIVE: [Color("ff5a3a"), 0.35, Color("ff9a5a")],
	Elites.GOLDEN: [Color("ffd23f"), 0.8, Color("ffd23f")],
}

static var _materials: Dictionary[String, ShaderMaterial] = {}


static func has(power: StringName) -> bool:
	return COLORS.has(power)


static func name_color(power: StringName) -> Color:
	return COLORS[power][2] if has(power) else Color.WHITE


static func tint(power: StringName) -> Color:
	return COLORS[power][0] if has(power) else Color.WHITE


## How much bigger than its sheet a body with `power` is drawn.
static func drawn_scale(power: StringName) -> float:
	return GIANT_DRAWN if power == Elites.GIANT else 1.0


## The ring for a body drawn `width` px wide.
static func ring(power: StringName, width: float) -> StringName:
	return StringName("elite_%s%s" % [power, "_big" if width >= BIG_FROM_PX else ""])


## Material of the sprite of `power` on a sheet with cells of `cell` px.
static func material(power: StringName, cell: Vector2i) -> ShaderMaterial:
	var key: String = "%s/%s" % [power, cell]
	if not _materials.has(key):
		var look: ShaderMaterial = ShaderMaterial.new()
		look.shader = SHADER
		look.set_shader_parameter(&"tint", Color(tint(power), COLORS[power][1] as float))
		look.set_shader_parameter(&"size", drawn_scale(power))
		look.set_shader_parameter(&"cell", Vector2(cell))
		_materials[key] = look
	return _materials[key]
