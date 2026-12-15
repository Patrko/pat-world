class_name CombatFixture
extends RefCounted
## Helpers for combat tests: a grass map with player 1 facing right and a Simulation.

## Feet (168, 168): feet centre (168, 165) on tile (10, 10).
const START: Vector2 = Vector2(168, 168)

var state: GameState
var sim: Simulation
var player: PlayerState


func _init(rng_seed: int = 7, size: int = 30) -> void:
	state = MapFixture.grass_state(size, size, rng_seed)
	player = MapFixture.add_player(state, START)
	player.facing = Vector2i.RIGHT
	sim = Simulation.new(state)


## The player's feet centre (the centre of its hit arcs).
func center() -> Vector2:
	return Interaction.feet_center(player.position)


## Spawns enemy `def_id` with its body centre at `body_center`; `hp` > 0 overrides its HP.
func enemy(def_id: StringName, body_center: Vector2, hp: int = 0) -> EntityState:
	var radius: float = ContentDB.enemy(def_id).body_radius_px
	var e: EntityState = Enemies.spawn(state, def_id, body_center + Vector2(0.0, Enemies.box_for_radius(radius).y * 0.5))
	if hp > 0:
		e.hp = hp
	return e


## Puts `count` x `item_id` in hotbar slot 0 and selects it (&"" empties it).
func hold(item_id: StringName, count: int = 1) -> void:
	player.inventory.set_slot(0, null if item_id.is_empty() else ItemStack.new(item_id, count))
	player.hotbar_index = 0


## Submits `cmd` (if any) and runs one step; returns its events.
func step(cmd: Command = null) -> Array[GameEvent]:
	if cmd != null:
		sim.submit(cmd)
	return sim.step()


## Runs `n` steps and returns all their events.
func steps(n: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for i: int in n:
		out.append_array(sim.step())
	return out


static func of_type(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


## Reason of the first command_rejected event, "" when none.
static func rejection(events: Array[GameEvent]) -> String:
	for e: GameEvent in events:
		if e.type == &"command_rejected":
			return str(e.data.get("reason", ""))
	return ""


func place_wall(tile: Vector2i) -> void:
	state.world.structures[tile] = WorldState.make_structure_entry(&"wall")
