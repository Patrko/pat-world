class_name EggsView
extends Node
## The dragon eggs that lie in the world (SPEC 11.3): WorldView draws the structure, this
## gives its sprite the frame of WorldState.eggs (AnimalLooks.egg_frame): whole while it is
## cold, glowing by a fire, cracks as the day goes by, and in the end it shakes now and then.
## Reads the state, so it is right after loading and a resync. View only.

const STEP_SECONDS: float = 0.05

var world_view: WorldView = null

var _time: float = 0.0
var _left: float = 0.0


func _init() -> void:
	name = "EggsView"


## One frame for `state`.
func update(state: GameState, delta: float) -> void:
	if state.world.eggs.is_empty():
		return
	_time += delta
	_left -= delta
	if _left > 0.0:
		return
	_left = STEP_SECONDS
	for tile: Vector2i in state.world.eggs:
		var sprite: Sprite2D = world_view.structure_sprite(tile)
		if sprite == null or state.world.structure_id_at(tile) != Pets.EGG:
			continue
		var progress: float = Pets.egg_progress(state, tile)
		var egg: Dictionary = state.world.eggs[tile]
		var warm: bool = SerialUtil.to_int(egg.get(Pets.KEY_EGG_WARM_SINCE), -1) >= 0
		var time: float = _time + float(posmod(tile.x * 5 + tile.y * 3, 8)) * 0.37
		sprite.frame = AnimalLooks.egg_frame(progress, warm, time)
		if progress >= AnimalLooks.EGG_SHAKE_FROM:
			sprite.offset.x = -8.0 + float(AnimalLooks.egg_shake(progress, time))
