class_name ProjectilesView
extends Node2D
## Draws every projectile entity (EntityState.KIND_PROJECTILE) as a ProjectileView,
## diffed once per tick (sync()) like EnemiesView. A projectile seen first in the tick
## it was fired (projectile_spawned) slides in from where it was fired; on
## projectile_removed its view flies to the end point and then frees itself. Add it to
## WorldView.entities_root (y-sorted). View only.

var _views: Dictionary[int, ProjectileView] = {}
## Ids fired since the last sync.
var _fresh: Dictionary[int, bool] = {}
var _synced_tick: int = -1


func _init() -> void:
	name = "Projectiles"
	y_sort_enabled = true


func _ready() -> void:
	GameServer.projectile_spawned.connect(_on_projectile_spawned)
	GameServer.projectile_removed.connect(_on_projectile_removed)


func _exit_tree() -> void:
	if GameServer.projectile_spawned.is_connected(_on_projectile_spawned):
		GameServer.projectile_spawned.disconnect(_on_projectile_spawned)
		GameServer.projectile_removed.disconnect(_on_projectile_removed)


## Updates the views to `state` (once per tick).
func sync(state: GameState) -> void:
	if state == null or state.tick == _synced_tick:
		return
	_synced_tick = state.tick
	var seen: Dictionary[int, bool] = {}
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind != EntityState.KIND_PROJECTILE:
			continue
		seen[id] = true
		var view: ProjectileView = _views.get(id, null)
		if view == null:
			view = ProjectileView.new()
			add_child(view)
			view.setup(entity, state.tick, _fresh.has(id))
			_views[id] = view
		else:
			view.push_state(entity, state.tick)
	for id: int in _views.keys():
		if not seen.has(id):
			_views[id].queue_free()
			_views.erase(id)
	_fresh.clear()


## The state is another object now (a co-op resync): every projectile is drawn anew.
func resync() -> void:
	_synced_tick = -1
	for id: int in _views:
		_views[id].queue_free()
	_views.clear()


func count() -> int:
	return _views.size()


func view_of(entity_id: int) -> ProjectileView:
	return _views.get(entity_id, null)


## Projectile `entity_id` was fired (this tick).
func on_projectile_spawned(entity_id: int) -> void:
	_fresh[entity_id] = true


## Projectile `entity_id` ended at `at` in tick `tick`.
func on_projectile_removed(entity_id: int, at: Vector2, tick: int) -> void:
	_fresh.erase(entity_id)
	var view: ProjectileView = _views.get(entity_id, null)
	if view == null:
		return
	_views.erase(entity_id)
	view.finish(at, tick)


func _on_projectile_spawned(entity_id: int, _def_id: StringName, _team: StringName) -> void:
	on_projectile_spawned(entity_id)


func _on_projectile_removed(entity_id: int, at: Vector2, _reason: String) -> void:
	var state: GameState = GameServer.state
	on_projectile_removed(entity_id, at, state.tick if state != null else 0)
