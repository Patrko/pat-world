class_name EnemiesView
extends Node2D
## Draws every enemy entity (EntityState.KIND_ENEMY) as an EnemyView. Views are created
## and removed by diffing GameState.entities once per tick (sync()), and every view gets
## that tick's state (position, facing, HP). Add it to WorldView.entities_root: it is
## y-sort enabled, so the enemies sort with the world. View only.
##
## Events (GameServer, or called directly by tests):
## - enemy_hit: the view's hurt + flash and HP bar, a damage number above it
##   (DamageNumbers, if set) and a hit spark at its body centre (fx_parent, if set).
## - enemy_killed: the view leaves the diff and plays its death (it frees itself).
## An enemy that leaves the state without a kill (despawn) is removed at once.

## Where damage numbers go (null = none).
var numbers: DamageNumbers = null
## Where hit sparks and death poofs go (null = this node).
var fx_parent: Node = null

## Entity id -> view (dying views are no longer listed).
var _views: Dictionary[int, EnemyView] = {}
var _synced_tick: int = -1


func _init() -> void:
	name = "Enemies"
	y_sort_enabled = true


func _ready() -> void:
	GameServer.enemy_hit.connect(on_enemy_hit)
	GameServer.enemy_killed.connect(on_enemy_killed)


func _exit_tree() -> void:
	if GameServer.enemy_hit.is_connected(on_enemy_hit):
		GameServer.enemy_hit.disconnect(on_enemy_hit)
		GameServer.enemy_killed.disconnect(on_enemy_killed)


## The ids to add and to remove to go from the views `shown` to the enemies `current`
## (both ascending in the result): {"added": Array[int], "removed": Array[int]}.
static func diff(current: Array[int], shown: Array[int]) -> Dictionary:
	var added: Array[int] = []
	var removed: Array[int] = []
	for id: int in current:
		if not shown.has(id):
			added.append(id)
	for id: int in shown:
		if not current.has(id):
			removed.append(id)
	added.sort()
	removed.sort()
	return {"added": added, "removed": removed}


## Living enemy entity ids of `state`, ascending.
static func enemy_ids(state: GameState) -> Array[int]:
	var out: Array[int] = []
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind == EntityState.KIND_ENEMY and entity.hp > 0:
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
	var current: Array[int] = enemy_ids(state)
	var changes: Dictionary = diff(current, shown)
	var removed: Array[int] = changes["removed"]
	for id: int in removed:
		var gone: EnemyView = _views[id]
		_views.erase(id)
		gone.queue_free()
	for id: int in current:
		var entity: EntityState = state.entities[id]
		var view: EnemyView = _views.get(id, null)
		if view == null:
			view = EnemyView.new()
			view.fx_parent = _fx_parent()
			add_child(view)
			view.setup(entity, state.tick)
			_views[id] = view
		else:
			view.push_state(entity, state.tick)


## Number of enemies shown (dying ones not counted).
func count() -> int:
	return _views.size()


## The view of enemy `entity_id`, or null.
func view_of(entity_id: int) -> EnemyView:
	return _views.get(entity_id, null)


func on_enemy_hit(_player_id: int, entity_id: int, damage: int, crit: bool, hp_left: int) -> void:
	var view: EnemyView = _views.get(entity_id, null)
	if view == null:
		return
	view.on_hit(damage, crit, hp_left)
	if numbers != null:
		numbers.add_damage(damage, crit, view.number_anchor())
	FxStrip.spawn(_fx_parent(), &"hit_spark", view.body_center())


func on_enemy_killed(entity_id: int, _def_id: StringName, _killer: int, _xp: int, _position: Vector2) -> void:
	var view: EnemyView = _views.get(entity_id, null)
	if view == null:
		return
	_views.erase(entity_id)
	view.die()


func _fx_parent() -> Node:
	return fx_parent if fx_parent != null else self
