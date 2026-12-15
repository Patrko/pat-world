class_name GroundItemsView
extends Node2D
## Draws every ground item entity (EntityState.KIND_GROUND_ITEM) as its 16x16 item icon
## at 1x, centred on the entity position, bobbing 1 px. Sprites are created and removed
## by diffing GameState.entities once per tick (sync()). Add this node to
## WorldView.entities_root: it is y-sort enabled, so its sprites sort with the world
## (sort point = entity position). View only.

## Ticks per bob half-cycle (1 px up, then back).
const BOB_TICKS: int = 10

## Entity id -> sprite.
var _sprites: Dictionary[int, Sprite2D] = {}
var _synced_tick: int = -1


func _init() -> void:
	name = "GroundItems"
	y_sort_enabled = true


## Updates the sprites to `state` (once per tick; calling again in the same tick does
## nothing).
func sync(state: GameState) -> void:
	if state == null or state.tick == _synced_tick:
		return
	_synced_tick = state.tick
	var seen: Dictionary[int, bool] = {}
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind != EntityState.KIND_GROUND_ITEM:
			continue
		seen[id] = true
		var sprite: Sprite2D = _sprites.get(id, null)
		if sprite == null:
			sprite = _new_sprite(entity)
			_sprites[id] = sprite
		sprite.position = entity.position.round()
		@warning_ignore("integer_division")
		var bob: int = ((state.tick + id * 7) / BOB_TICKS) % 2
		sprite.offset = Vector2(-8, -8 - bob)
	for id: int in _sprites.keys():
		if not seen.has(id):
			_sprites[id].queue_free()
			_sprites.erase(id)


## Number of ground item sprites shown.
func count() -> int:
	return _sprites.size()


func _new_sprite(entity: EntityState) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	var def: ItemDef = ContentDB.item(entity.def_id)
	if def == null:
		push_warning("GroundItemsView: unknown item %s" % entity.def_id)
	else:
		sprite.texture = UiAssets.item_icon(def.icon)
	add_child(sprite)
	return sprite
