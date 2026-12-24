class_name StructureBars
extends Node2D
## Health bars over damaged pieces (SPEC 11.5): while the local player holds a hammer every
## damaged piece on the screen has one, otherwise only what was hit in the last HIT_SECONDS.
## One node draws them all, in the style of EnemyHpBar but in the colour of the damage. It
## keeps its own list of damaged tiles from the events, so nothing goes over the whole base.
## View only.

const WIDTH: int = 14
const HEIGHT: int = 2
const HIT_SECONDS: float = 3.0
const TRACK_COLOR: Color = Color("150e26")
## By StructureCracks level: whole, light cracks, heavy cracks.
const COLORS: Array[Color] = [Color("5de05a"), Color("ffa62b"), Color("ff4d4d")]

var _damaged: Dictionary[Vector2i, bool] = {}
var _hit_left: Dictionary[Vector2i, float] = {}
var _shown: Array[Rect2i] = []


func _init() -> void:
	name = "StructureBars"
	z_index = EnemyHpBar.Z_INDEX
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Looks for the damaged pieces of `world` anew (after loading, a resync).
func rebuild(world: WorldState) -> void:
	_damaged.clear()
	_hit_left.clear()
	for tile: Vector2i in world.structures:
		if world.structures[tile].has(WorldState.KEY_HP):
			_damaged[tile] = true


func apply_event(world: WorldState, e: GameEvent) -> void:
	var value: Variant = e.data.get("tile")
	if not value is Vector2i:
		return
	var tile: Vector2i = value
	match e.type:
		&"structure_damaged", &"structure_repaired":
			_damaged[tile] = true
			_hit_left[tile] = HIT_SECONDS
			if not Structures.is_damaged(world, tile):
				_damaged.erase(tile)
		&"structure_removed":
			if not world.structures.has(tile):
				_damaged.erase(tile)
				_hit_left.erase(tile)


## The tiles that have a bar now, within `view` (world pixels).
func tiles_shown(world: WorldState, holds_hammer: bool, view: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in _damaged:
		if (holds_hammer or _hit_left.has(tile)) and world.structures.has(tile) \
				and view.has_point(WorldState.tile_center(tile)):
			out.append(tile)
	return out


func update_view(world: WorldState, holds_hammer: bool, view: Rect2, delta: float) -> void:
	for tile: Vector2i in _hit_left.keys():
		_hit_left[tile] -= delta
		if _hit_left[tile] <= 0.0:
			_hit_left.erase(tile)
	# [bar's corner, filled px, level] per bar, compared with what is drawn.
	var now: Array[Rect2i] = []
	for tile: Vector2i in tiles_shown(world, holds_hammer, view):
		var hp: int = Structures.hp_of(world, tile)
		var max_hp: int = Structures.max_hp_of(world, tile)
		var at: Vector2i = tile * WorldMap.TILE_SIZE + Vector2i(1, -2)
		now.append(Rect2i(at, Vector2i(fill_width(hp, max_hp), StructureCracks.level(hp, max_hp))))
	if now != _shown:
		_shown = now
		queue_redraw()


static func fill_width(hp: int, max_hp: int) -> int:
	if hp <= 0 or max_hp <= 0:
		return 0
	return clampi(ceili(float(WIDTH) * float(hp) / float(max_hp)), 1, WIDTH)


func _draw() -> void:
	for bar: Rect2i in _shown:
		draw_rect(Rect2(Vector2(bar.position) - Vector2.ONE, Vector2(WIDTH + 2, HEIGHT + 2)), TRACK_COLOR)
		draw_rect(Rect2(Vector2(bar.position), Vector2(bar.size.x, HEIGHT)), COLORS[bar.size.y])
