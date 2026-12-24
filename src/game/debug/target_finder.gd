class_name TargetFinder
extends RefCounted
## What the interact key means now (Interaction.target()), for the views that show it every
## frame (the brackets in main.gd, the HUD's prompt): looked up once per simulation tick,
## since the search goes through every animal near and far. View only.

static var _state_id: int = 0
static var _tick: int = -1
static var _player_id: int = 0
static var _tile: Vector2i = Vector2i.ZERO
static var _found: Dictionary = {}


## Interaction.target() of `player_id`, or with `controller` (a co-op client) target_at() its
## predicted tile. Read only: it is the same Dictionary until the next tick.
static func find(state: GameState, player_id: int, controller: PlayerController = null) -> Dictionary:
	var tile: Vector2i = controller.target_tile() if controller != null else Vector2i.ZERO
	var id: int = state.get_instance_id()
	if id == _state_id and state.tick == _tick and player_id == _player_id and tile == _tile and not _found.is_empty():
		return _found
	_state_id = id
	_tick = state.tick
	_player_id = player_id
	_tile = tile
	_found = Interaction.target_at(state, player_id, tile) if controller != null \
			else Interaction.target(state, player_id)
	return _found
