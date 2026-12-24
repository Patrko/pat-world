class_name Telegraphs
extends Node2D
## The ground telegraphs of enemy wind-ups (task 16b): one Telegraph per enemy winding
## up, created on GameServer.enemy_windup and advanced every frame (update(), called by
## CombatViews after the enemy views moved) with the enemy's state, the tick fraction
## and its drawn body centre (the EnemyView position plus the core body-centre offset,
## so the shape sits on the sprite). enemy_attacked strikes it at once (the hit flash
## starts on the frame of the hit); it also strikes by itself when the state leaves the
## wind-up. One that is missing although the state winds up (joined or synced again in the
## middle of it) starts from the state. The dragon's areas are DangerAreas'. Put it on the ground under the characters (CombatViews adds it to the
## WorldView just before entities_root): it never covers the player. View only.

## A telegraph started (`tick` = state.tick when the wind-up event was seen).
signal started(entity_id: int, attack_id: StringName, shape: StringName, tick: int)
## A telegraph completed at the strike (`tick` = state.tick then; `last_progress` = the
## progress drawn on the frame before).
signal finished(entity_id: int, attack_id: StringName, tick: int, last_progress: float)

## Enemy views, for the drawn positions (null: the state's positions).
var enemies: EnemiesView = null

var _by_entity: Dictionary[int, Telegraph] = {}
var _looked_tick: int = -1


func _init() -> void:
	name = "Telegraphs"


func _ready() -> void:
	GameServer.enemy_windup.connect(_on_enemy_windup)
	GameServer.enemy_attacked.connect(_on_enemy_attacked)


func _exit_tree() -> void:
	if GameServer.enemy_windup.is_connected(_on_enemy_windup):
		GameServer.enemy_windup.disconnect(_on_enemy_windup)
		GameServer.enemy_attacked.disconnect(_on_enemy_attacked)


## Starts the telegraph of enemy `entity_id` winding up `attack_id` for `ticks` in
## `state` (replaces one still showing). Null when the enemy or attack is unknown.
func start(state: GameState, entity_id: int, attack_id: StringName, ticks: int) -> Telegraph:
	var entity: EntityState = state.entities.get(entity_id, null) if state != null else null
	if entity == null or DangerRules.is_dragon(entity):
		return null
	var attack: Dictionary = Telegraph.attack_of(Enemies.def_of(entity), attack_id)
	if attack.is_empty():
		return null
	_remove(entity_id)
	var t: Telegraph = Telegraph.create(entity_id, attack, EnemyAI.aim_of(entity), ticks)
	t.position = InterpolatedBody.pixel_round(anchor_of(entity))
	add_child(t)
	_by_entity[entity_id] = t
	started.emit(entity_id, attack_id, t.shape, state.tick)
	return t


## The strike of enemy `entity_id` (enemy_attacked).
func strike(state: GameState, entity_id: int) -> void:
	var t: Telegraph = _by_entity.get(entity_id, null)
	if t == null or t.struck:
		return
	t.strike()
	finished.emit(entity_id, t.attack_id, state.tick if state != null else -1, t.progress_before_strike)


## One frame for every telegraph.
func update(state: GameState, fraction: float, delta: float) -> void:
	if state == null:
		return
	if state.tick != _looked_tick:
		_looked_tick = state.tick
		_start_missing(state)
	if _by_entity.is_empty():
		return
	for id: int in _by_entity.keys():
		var t: Telegraph = _by_entity[id]
		var entity: EntityState = state.entities.get(id, null)
		var was_struck: bool = t.struck
		var anchor: Vector2 = anchor_of(entity) if entity != null else t.position
		if not t.advance(entity, fraction, delta, anchor):
			_by_entity.erase(id)
			continue
		if t.struck and not was_struck:
			finished.emit(id, t.attack_id, state.tick, t.progress_before_strike)


## The telegraph of enemy `entity_id`, or null.
func telegraph_of(entity_id: int) -> Telegraph:
	return _by_entity.get(entity_id, null)


func count() -> int:
	return _by_entity.size()


## Drawn body centre of `entity`: its view's position (interpolated, whole pixels) plus
## the core's body-centre offset; the state's body centre when it has no view.
func anchor_of(entity: EntityState) -> Vector2:
	var offset: Vector2 = Enemies.body_center(entity) - entity.position
	var view: EnemyView = enemies.view_of(entity.id) if enemies != null else null
	if view == null:
		return entity.position + offset
	return view.position + offset.round()


func _start_missing(state: GameState) -> void:
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.ai_state != EnemyAI.STATE_WINDUP or entity.kind != EntityState.KIND_ENEMY or _by_entity.has(id) \
				or entity.hp <= 0 or DangerRules.is_dragon(entity):
			continue
		var attack: Dictionary = Telegraph.attack_of(Enemies.def_of(entity), EnemyAI.attack_id_of(entity))
		if not attack.is_empty():
			start(state, id, EnemyDef.attack_id(attack), EnemyDef.attack_windup_ticks(attack))


func _remove(entity_id: int) -> void:
	var old: Telegraph = _by_entity.get(entity_id, null)
	if old != null:
		_by_entity.erase(entity_id)
		old.queue_free()


func _on_enemy_windup(entity_id: int, attack_id: StringName, ticks: int) -> void:
	start(GameServer.state, entity_id, attack_id, ticks)


func _on_enemy_attacked(entity_id: int, _attack_id: StringName) -> void:
	strike(GameServer.state, entity_id)
