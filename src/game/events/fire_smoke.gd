class_name FireSmoke
extends ChipParticles
## A little smoke over the campfires the rain put out (Campfires.is_out), and a thick puff in
## the moment one goes out. Reads the fires that are out from the state every CHECK_SECONDS,
## so a loaded world smokes too. View only.

const CAPACITY: int = 64
const CHECK_SECONDS: float = 0.5
const GAP_SECONDS: Vector2 = Vector2(0.25, 0.55)
const PUFFS: int = 9
const COLORS: Array[Color] = [Color("9a94a8b0"), Color("7a7488b0"), Color("b8b2c4b0")]

var fires: Array[Vector2i] = []
var _waits: Dictionary[Vector2i, float] = {}
var _check: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	super(CAPACITY, false)
	name = "FireSmoke"
	set_process(false)


func update(world: WorldState, view: Rect2, delta: float) -> void:
	advance(delta)
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_SECONDS
		fires = fires_out(world, view)
	for tile: Vector2i in fires:
		var wait: float = _waits.get(tile, 0.0) - delta
		if wait <= 0.0:
			wait = _rng.randf_range(GAP_SECONDS.x, GAP_SECONDS.y)
			_puff(tile, 1.0)
		_waits[tile] = wait


## The fire on `tile` goes out now.
func hiss(tile: Vector2i) -> void:
	_check = 0.0
	for i: int in PUFFS:
		_puff(tile, 1.8)


## The next update() looks again.
func forget() -> void:
	_check = 0.0
	_waits.clear()


## Campfires in `view` that are out. Pure.
static func fires_out(world: WorldState, view: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in world.working_structures(StructureDef.WORK_FIRE):
		if Campfires.is_out(world, tile) and view.has_point(WorldState.tile_center(tile)):
			out.append(tile)
	return out


func _puff(tile: Vector2i, speed: float) -> void:
	var at: Vector2 = WorldState.tile_center(tile) + Vector2(_rng.randi_range(-3, 3), _rng.randi_range(-1, 2))
	var way: Vector2 = Vector2(_rng.randf_range(-3.0, 5.0) * speed, -_rng.randf_range(9.0, 15.0) * speed)
	spawn(at, way, _rng.randf_range(0.9, 1.5), 2.0, NO_FLOOR, COLORS[_rng.randi() % COLORS.size()], Vector2(2, 2))
