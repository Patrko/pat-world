class_name StatusOverlays
extends RefCounted
## Puts a StatusOverlay on every body with a status effect: players, friends, enemies and
## animals. Read from the state every frame, so it is right after joining, after a resync and
## when an effect ends without an event (death). A frozen or stunned body stands still in its
## pose. View only.

var fx: WastesFx = null
## Body key (entity id, or -player id) -> its overlay; a view that is freed takes it along.
var _overlays: Dictionary[int, StatusOverlay] = {}
## Bodies that stand still now -> their picture.
var _frozen: Dictionary[int, AnimatedCharacter] = {}
## Feet of the burning bodies on the screen, for the lights.
var burning_at: Array[Vector2] = []


func _init(p_fx: WastesFx = null) -> void:
	fx = p_fx


func update(state: GameState, delta: float) -> void:
	burning_at.clear()
	var seen: Dictionary[int, bool] = {}
	for id: int in state.players:
		var player: PlayerState = state.players[id]
		if not player.effects.is_empty() and not player.fainted:
			var view: PlayerView = fx.view_of(id)
			if view != null and _show(-id, view, view.visual, player.effects, delta):
				seen[-id] = true
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.effects.is_empty() or entity.hp <= 0:
			continue
		var body: Node2D = fx.body_of(id)
		var visual: AnimatedCharacter = null
		if body is EnemyView:
			visual = (body as EnemyView).visual
		elif body is AnimalView:
			visual = (body as AnimalView).visual
		if visual != null and _show(id, body, visual, entity.effects, delta):
			seen[id] = true
	for key: int in _overlays.keys():
		if not seen.has(key):
			_drop(key)


## Bodies with an overlay (tests).
func count() -> int:
	return _overlays.size()


func overlay_of(key: int) -> StatusOverlay:
	return _overlays.get(key, null)


func clear() -> void:
	for key: int in _overlays.keys():
		_drop(key)


func _show(key: int, body: Node2D, visual: AnimatedCharacter, effects: Dictionary[StringName, Vector2i], delta: float) -> bool:
	var overlay: StatusOverlay = _overlay_on(key, body)
	overlay.show_effects(effects, StatusOverlay.is_big_body(visual.art_rect()), visual.art_height(), visual.position, delta)
	var stands: bool = effects.has(StatusEffects.FROZEN) or effects.has(StatusEffects.STUNNED)
	visual.is_frozen = stands
	if stands:
		_frozen[key] = visual
	else:
		_frozen.erase(key)
	if effects.has(StatusEffects.BURNING) and fx.is_near(body.position):
		burning_at.append(body.position)
	return true


func _overlay_on(key: int, body: Node2D) -> StatusOverlay:
	var held: Variant = _overlays.get(key)
	if is_instance_valid(held):
		var old: StatusOverlay = held
		if old.get_parent() == body:
			return old
		old.queue_free()
	var overlay: StatusOverlay = StatusOverlay.new()
	body.add_child(overlay)
	_overlays[key] = overlay
	return overlay


func _drop(key: int) -> void:
	var held: Variant = _overlays.get(key)
	if is_instance_valid(held):
		(held as StatusOverlay).queue_free()
	_overlays.erase(key)
	var body: Variant = _frozen.get(key)
	if is_instance_valid(body):
		(body as AnimatedCharacter).is_frozen = false
	_frozen.erase(key)
