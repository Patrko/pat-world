class_name NpcsView
extends Node2D
## Draws every NPC entity (EntityState.KIND_NPC) as an NpcView (task 19b). Views are
## created and removed by diffing GameState.entities once per tick (sync()), as
## EnemiesView does; every view gets that tick's state (position, facing), its quest
## bubble (NpcRules.bubble_for for `player_id`) and whether that player is in a dialogue
## with it. Add it to WorldView.entities_root: it is y-sort enabled, so the NPCs sort
## with the player, the enemies and the world. View only.
##
## Every frame (update_views(state, delta, player_position), after GameServer stepped):
## sync, then per view the name label (NpcRules.label_wanted by the distance to the
## player's drawn feet), the facing target in a dialogue (the player) and the talk loop
## (NpcRules.talk_wanted: in a dialogue with the player and, when `reveal_probe` is set,
## only while it returns true, i.e. the dialogue box's text is revealing).
##
## Events (GameServer, or called directly by tests):
## - trader_arrived: the trader's view plays its arrival (dust puff, fade-in) when it is
##   created by the next sync (or at once if it already exists).
## - trader_left: the view leaves the diff and becomes a ghost (puff, fade-out, frees
##   itself), since the entity is already gone from the state.
## An NPC that leaves the state any other way is removed at once.

## Player whose quests, dialogue and distance count (local player).
var player_id: int = GameServer.local_player_id
## Where dust puffs go (null = this node).
var fx_parent: Node = null
## Optional `func() -> bool`: true while the dialogue box's text is still revealing.
## Unset: the talk loop runs for as long as the dialogue is open.
var reveal_probe: Callable = Callable()

## Entity id -> view (ghosts are no longer listed).
var _views: Dictionary[int, NpcView] = {}
## Entity ids whose next created view plays the arrival.
var _arriving: Dictionary[int, bool] = {}
## Entity id -> pixels it steps down from its door when its view is created.
var _coming_out: Dictionary[int, int] = {}
var _synced_tick: int = -1


func _init() -> void:
	name = "Npcs"
	y_sort_enabled = true


func _ready() -> void:
	GameServer.trader_arrived.connect(on_trader_arrived)
	GameServer.trader_left.connect(on_trader_left)
	GameServer.npc_went_inside.connect(on_went_inside)
	GameServer.npc_came_out.connect(on_came_out)
	GameServer.npc_knocked.connect(on_knocked)


func _exit_tree() -> void:
	if GameServer.trader_arrived.is_connected(on_trader_arrived):
		GameServer.trader_arrived.disconnect(on_trader_arrived)
		GameServer.trader_left.disconnect(on_trader_left)
		GameServer.npc_went_inside.disconnect(on_went_inside)
		GameServer.npc_came_out.disconnect(on_came_out)
		GameServer.npc_knocked.disconnect(on_knocked)


## NPC entity ids of `state`, ascending.
static func npc_ids(state: GameState) -> Array[int]:
	var out: Array[int] = []
	for id: int in state.entities:
		if state.entities[id].kind == EntityState.KIND_NPC:
			out.append(id)
	out.sort()
	return out


## Updates the views to `state` (once per tick; again in the same tick does nothing).
func sync(state: GameState) -> void:
	if state == null or state.tick == _synced_tick:
		return
	_synced_tick = state.tick
	var shown: Array[int] = []
	shown.assign(_views.keys())
	var current: Array[int] = npc_ids(state)
	var changes: Dictionary = EnemiesView.diff(current, shown)
	var removed: Array[int] = changes["removed"]
	for id: int in removed:
		var gone: NpcView = _views[id]
		_views.erase(id)
		gone.queue_free()
	var player: PlayerState = state.players.get(player_id, null)
	for id: int in current:
		var entity: EntityState = state.entities[id]
		var view: NpcView = _views.get(id, null)
		if view == null:
			view = NpcView.new()
			view.fx_parent = _fx_parent()
			add_child(view)
			view.setup(entity, state.tick)
			_views[id] = view
			if _arriving.has(id):
				view.arrive()
			elif _coming_out.has(id):
				view.come_out(_coming_out[id])
		else:
			view.push_state(entity, state.tick)
		view.set_bubble(NpcRules.bubble_for(state, player_id, entity))
		view.set_dialogue(player != null and player.dialogue_npc == id)
	_arriving.clear()
	_coming_out.clear()


## The state is another object now (a co-op resync): as EnemiesView.resync().
func resync(state: GameState) -> void:
	_synced_tick = -1
	for id: int in _views.keys():
		var entity: EntityState = state.entities.get(id, null)
		if entity == null or entity.def_id != _views[id].def_id:
			_views[id].queue_free()
			_views.erase(id)


## Per frame: sync(state), then labels, dialogue facing and talk against the player's
## drawn feet `player_position`.
func update_views(state: GameState, _delta: float, player_position: Vector2) -> void:
	sync(state)
	var revealing: bool = reveal_probe.is_valid() and bool(reveal_probe.call())
	for id: int in _views:
		var view: NpcView = _views[id]
		var d: float = NpcRules.feet_distance(player_position, view.position)
		view.set_label_wanted(NpcRules.label_wanted(d, view.label_wanted()))
		var talking: bool = view.in_dialogue()
		view.set_dialogue(talking, player_position)
		view.set_talking(NpcRules.talk_wanted(talking, reveal_probe.is_valid(), revealing))


## Number of NPCs shown (ghosts not counted).
func count() -> int:
	return _views.size()


## Entity ids with a view (no ghosts).
func view_ids() -> Array[int]:
	return _views.keys()


## The view of NPC entity `entity_id`, or null.
func view_of(entity_id: int) -> NpcView:
	return _views.get(entity_id, null)


func on_trader_arrived(entity_id: int, _tile: Vector2i) -> void:
	var view: NpcView = _views.get(entity_id, null)
	if view != null:
		view.arrive()
	else:
		_arriving[entity_id] = true


func on_trader_left(entity_id: int) -> void:
	_arriving.erase(entity_id)
	var view: NpcView = _views.get(entity_id, null)
	if view == null:
		return
	_views.erase(entity_id)
	view.leave()


## An NPC went into its house: its view takes a step to the door and fades (SPEC 11.8).
func on_went_inside(_npc_id: StringName, entity_id: int, _position: Vector2) -> void:
	_coming_out.erase(entity_id)
	var view: NpcView = _views.get(entity_id, null)
	if view == null:
		return
	_views.erase(entity_id)
	view.go_inside()


func on_came_out(_npc_id: StringName, entity_id: int, _position: Vector2) -> void:
	_coming_out[entity_id] = NpcView.DOOR_STEP_PX


## After a knock it stands in the doorway: it appears there without a step.
func on_knocked(_player_id: int, _npc_id: StringName, entity_id: int, _tile: Vector2i) -> void:
	_coming_out[entity_id] = 0


func _fx_parent() -> Node:
	return fx_parent if fx_parent != null else self
