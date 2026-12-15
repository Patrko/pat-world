extends Node
## Dev scene for the task 7 screenshots of the HUD and the day/night tint. Capture it
## windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/hud_noon.tscn --out=docs/screenshots/task7_noon.png --delay=0.5
## hud_noon.tscn, hud_dusk.tscn and hud_night.tscn only differ in `clock_time`.
##
## Before it instances main.tscn it stages a sample situation by writing
## GameServer.state directly. Dev only: views never do this. The clock is set to
## `clock_time` on day `day`; the player stands on the free tile below the nearest live
## tree, facing it (prompt "[E] Chop"); the hotbar holds a few items with the axe
## selected; health, hunger and stamina are partly drained.

const MAIN_SCENE: String = "res://main.tscn"
## Search radius for a tree around the spawn, in tiles.
const SEARCH_RADIUS: int = 12
const TREES: Array[StringName] = [&"oak_tree", &"pine_tree"]
## [item_id, count] for hotbar slots 0.. in order.
const HOTBAR: Array[Array] = [
	[&"stone_axe", 1], [&"wood", 14], [&"stone", 6], [&"berries", 5], [&"torch", 3], [&"wheat_seeds", 8],
]
const HP: int = 72
const HUNGER: float = 58.0
const STAMINA: float = 35.0

## "HH:MM", 24 h.
@export var clock_time: String = "12:00"
@export var day: int = 3


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("hud_preview: no game running")
		return
	_stage(state, state.players[1])
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	add_child(packed.instantiate())


func _stage(state: GameState, player: PlayerState) -> void:
	var parts: PackedStringArray = clock_time.split(":")
	var hour: int = parts[0].to_int()
	var minute: int = parts[1].to_int() if parts.size() > 1 else 0
	state.clock.tick_in_day = ClockState.ticks_at(hour, minute)
	state.clock.day = day
	var stand: Vector2i = _tile_below_tree(state, WorldMap.world_to_tile(Interaction.feet_center(player.position)))
	if stand != Vector2i(-1, -1):
		var center: Vector2 = Vector2(stand * WorldMap.TILE_SIZE) + Vector2.ONE * (WorldMap.TILE_SIZE * 0.5)
		player.position = center + Vector2(0.0, Collision.PLAYER_BOX.y * 0.5)
		player.facing = Vector2i.UP
	else:
		push_warning("hud_preview: no tree within %d tiles" % SEARCH_RADIUS)
	for i: int in HOTBAR.size():
		var item_id: StringName = HOTBAR[i][0]
		var count: int = HOTBAR[i][1]
		player.inventory.set_slot(i, ItemStack.new(item_id, count))
	player.hotbar_index = 0
	player.hp = HP
	player.hunger = HUNGER
	player.stamina = STAMINA


## The free tile right below the live tree nearest to `origin`, or (-1, -1).
func _tile_below_tree(state: GameState, origin: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = 1 << 30
	for dy: int in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for dx: int in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			var tree: Vector2i = origin + Vector2i(dx, dy)
			var below: Vector2i = tree + Vector2i.DOWN
			if not TREES.has(state.world.live_node_at(tree)) or Collision.is_tile_blocked(state, below):
				continue
			var distance: int = dx * dx + (dy + 1) * (dy + 1)
			if distance < best_distance:
				best_distance = distance
				best = below
	return best
