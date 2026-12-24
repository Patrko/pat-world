class_name MapFixture
extends RefCounted
## Small hand-made worlds for movement, survival and interaction tests: a grass map of
## a given size (no worldgen), with helpers to add water, nodes and a player.


## A GameState with a `width` x `height` all-grass map and an RNG seeded `rng_seed`.
## Enemy spawning (SpawnSystem) and the world events (WorldEvents.enabled) are off: tests
## that want them turn them on.
static func grass_state(width: int, height: int, rng_seed: int = 1) -> GameState:
	var state: GameState = GameState.new()
	state.world.enemy_spawning = false
	state.world.events.enabled = false
	state.world.seed = rng_seed
	state.world.width = width
	state.world.height = height
	var map: WorldMap = WorldMap.new(width, height)
	map.terrain.fill(Terrain.GRASS)
	state.world.map = map
	state.rng = RngService.new(rng_seed)
	return state


static func set_water(state: GameState, tile: Vector2i) -> void:
	state.world.map.terrain[state.world.map.index_of(tile)] = Terrain.WATER_DEEP


static func set_node(state: GameState, tile: Vector2i, node_id: StringName) -> void:
	state.world.map.nodes[tile] = node_id


## Adds player `id` with its feet at `pos`, spawn point `spawn` (defaults to `pos`).
static func add_player(state: GameState, pos: Vector2, id: int = 1, spawn: Vector2 = Vector2.INF) -> PlayerState:
	var player: PlayerState = PlayerState.new(id)
	player.position = pos
	player.spawn_point = pos if spawn == Vector2.INF else spawn
	state.players[id] = player
	return player
