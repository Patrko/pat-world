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


## The state after saving it as JSON (as SaveFormat does) and loading it again (with the same map).
func reloaded() -> GameState:
	var map: WorldMap = state.world.map
	map.world_seed = state.world.seed
	map.gen_version = state.world.gen_version
	var text: String = JSON.stringify(SerialUtil.json_safe(state.to_dict()), "", false, true)
	return GameState.from_dict(SerialUtil.from_json_safe(JSON.parse_string(text)), map)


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


## Puts the player's feet centre at `feet_center` (a teleport, for AI tests).
func put_player(feet_center: Vector2) -> void:
	player.position = feet_center + Vector2(0.0, Collision.PLAYER_BOX.y * 0.5)


## Gives `e` AI memory at its position in pack `pack` (0 = none).
func with_ai(e: EntityState, pack: int = 0) -> EntityState:
	EnemyAI.init_ai(e, e.position, pack, state.rng.stream(EnemyAI.RNG_STREAM), state.tick)
	return e


## Puts `e` (with AI) straight into a fight against player 1: state chase, ready to attack
## with attack index `attack_index`.
func engage(e: EntityState, attack_index: int = 0) -> void:
	if not EnemyAI.has_ai(e):
		with_ai(e)
	e.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_CHASE)
	e.ai_state = EnemyAI.STATE_CHASE
	e.ai[EnemyAI.KEY_TARGET] = float(player.id)
	e.ai[EnemyAI.KEY_NEXT_ATTACK] = float(attack_index)
	e.ai[EnemyAI.KEY_READY_TICK] = 0.0


## The states `entity_id` entered, in order, from `enemy_state_changed` events.
static func states_of(events: Array[GameEvent], entity_id: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for e: GameEvent in events:
		if e.type == &"enemy_state_changed" and e.data.get("entity_id") == entity_id:
			out.append(e.data["state"])
	return out


## Steps until an event of `type` appears (at most `max_ticks` steps); returns all the
## events of those steps (empty-handed callers check with of_type).
func steps_until(type: StringName, max_ticks: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for i: int in max_ticks:
		var events: Array[GameEvent] = sim.step()
		out.append_array(events)
		if not of_type(events, type).is_empty():
			break
	return out


## Steps until `e` is in AI state `ai_state` (at most `max_ticks` steps); returns all the
## events of those steps.
func steps_until_state(e: EntityState, ai_state: StringName, max_ticks: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for i: int in max_ticks:
		out.append_array(sim.step())
		if EnemyAI.state_of(e) == ai_state:
			break
	return out
