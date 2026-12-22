class_name GroundItemsView
extends Node2D
## Draws every ground item entity (EntityState.KIND_GROUND_ITEM) as its 16x16 item icon
## at 1x, centred on the entity position, bobbing 1 px, over a DropShadow that stays on
## the ground (task 23c). Sprites are created and removed
## by diffing GameState.entities once per tick (sync()). Add this node to
## WorldView.entities_root: it is y-sort enabled, so its sprites sort with the world
## (sort point = entity position). View only.
##
## Task 14 (animate(), once per frame after sync()):
## - an item that appears after the first sync hops (FeedbackRules.hop_px: up 6 px and
##   down over 0.3 s) before it bobs;
## - while the local player (`player_id`) could pick it up (dropper delay over, room in
##   the inventory: FeedbackRules.inventory_fits) and its feet centre is within
##   FeedbackRules.MAGNET_RADIUS_PX, the icon is drawn pulled toward the feet
##   (FeedbackRules.magnet_offset, eased), in whole pixels; the sort point moves with it.
##   Cosmetic only: PickupSystem decides the pickup.
## - note_pickup() (WorldFeedback calls it on items_gained with source "pickup" for the
##   local player): at the next sync, items of those ids that vanished, or shrank, near
##   the player emit `picked_up` with their drawn position and icon (WorldFeedback
##   flies the icon into the player). Other vanished items just go.

## A picked-up icon left the ground at `at` (world px, drawn position).
signal picked_up(item_id: StringName, at: Vector2, texture: Texture2D)

## Ticks per bob half-cycle (1 px up, then back).
const BOB_TICKS: int = 10
## A vanished item counts as picked up within this distance of the feet centre.
const PICKUP_SLACK_PX: float = 10.0


class Item:
	extends RefCounted
	var sprite: Sprite2D = null
	var def_id: StringName = &""
	## Entity position (whole px).
	var base: Vector2 = Vector2.ZERO
	var count: int = 0
	var bob: int = 0
	## Seconds since it appeared; < 0: no hop.
	var hop_t: float = -1.0
	var pickable: bool = false
	var magnet: Vector2 = Vector2.ZERO
	var seen_tick: int = -1


## Local player for the magnet.
var player_id: int = GameServer.local_player_id

## Entity id -> item.
var _items: Dictionary[int, Item] = {}
var _synced_tick: int = -1
var _first_sync: bool = true
var _pickup_items: Dictionary = {}
var _feet: Vector2 = Vector2(INF, INF)
## Reused list of vanished ids (no allocation while nothing vanishes).
var _gone: Array[int] = []


func _init() -> void:
	name = "GroundItems"
	y_sort_enabled = true


## Items of `items` ({item_id: count}) were just picked up by the local player.
func note_pickup(items: Dictionary) -> void:
	for key: Variant in items:
		_pickup_items[StringName(str(key))] = true


## Updates the sprites to `state` (once per tick; calling again in the same tick does
## nothing).
func sync(state: GameState) -> void:
	if state == null or state.tick == _synced_tick:
		return
	_synced_tick = state.tick
	var player: PlayerState = state.players.get(player_id, null)
	if player != null:
		_feet = Interaction.feet_center(player.position)
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind != EntityState.KIND_GROUND_ITEM:
			continue
		var item: Item = _items.get(id, null)
		var count: int = GroundItems.count_of(entity)
		if item == null:
			item = _new_item(entity)
			item.count = count
			item.hop_t = -1.0 if _first_sync else 0.0
			_items[id] = item
		elif count < item.count:
			if _pickup_items.has(item.def_id):
				picked_up.emit(item.def_id, _drawn(item), item.sprite.texture)
			item.count = count
		item.seen_tick = state.tick
		item.base = entity.position.round()
		@warning_ignore("integer_division")
		item.bob = ((state.tick + id * 7) / BOB_TICKS) % 2
		item.pickable = player != null and not player.fainted and player.hp > 0 \
				and GroundItems.can_pick_up(entity, player_id, state.tick) \
				and FeedbackRules.inventory_fits(player.inventory, entity.def_id)
		if item.hop_t < 0.0 or item.hop_t >= FeedbackRules.HOP_SECONDS:
			_place(item)
	for id: int in _items:
		if _items[id].seen_tick != state.tick:
			_gone.append(id)
	for id: int in _gone:
		var gone: Item = _items[id]
		var at: Vector2 = _drawn(gone)
		if _pickup_items.has(gone.def_id) and at.distance_to(_feet) <= GroundItems.PICKUP_RADIUS_PX + PICKUP_SLACK_PX:
			picked_up.emit(gone.def_id, at, gone.sprite.texture)
		gone.sprite.queue_free()
		_items.erase(id)
	if not _gone.is_empty():
		_gone.clear()
	if not _pickup_items.is_empty():
		_pickup_items.clear()
	_first_sync = false


## The state is another object now (a co-op resync): items that are something else in it go,
## and the ones that appear lie there already (no hop).
func resync(state: GameState) -> void:
	_synced_tick = -1
	_first_sync = true
	for id: int in _items.keys():
		var entity: EntityState = state.entities.get(id, null)
		if entity == null or entity.def_id != _items[id].def_id:
			_items[id].sprite.queue_free()
			_items.erase(id)


## One frame: hops and the magnet toward the local player's drawn feet centre `feet`.
func animate(delta: float, feet: Vector2) -> void:
	for id: int in _items:
		var item: Item = _items[id]
		if item.hop_t >= 0.0 and item.hop_t < FeedbackRules.HOP_SECONDS:
			item.hop_t += delta
		var target: Vector2 = Vector2.ZERO
		if item.pickable:
			target = FeedbackRules.magnet_offset(item.base, feet)
		item.magnet = FeedbackRules.ease_toward(item.magnet, target, delta)
		if item.magnet.length_squared() < 0.04 and target == Vector2.ZERO:
			item.magnet = Vector2.ZERO
		_place(item)


## Number of ground item sprites shown.
func count() -> int:
	return _items.size()


## Sprite of ground item entity `id` (tests), or null.
func sprite_of(id: int) -> Sprite2D:
	var item: Item = _items.get(id, null)
	return null if item == null else item.sprite


func _place(item: Item) -> void:
	item.sprite.position = item.base + item.magnet.round()
	var hop: int = FeedbackRules.hop_px(item.hop_t)
	item.sprite.offset = Vector2(-8, -8 - item.bob - hop)


## Drawn centre of `item`'s icon (world px).
func _drawn(item: Item) -> Vector2:
	return item.sprite.position + item.sprite.offset + Vector2(8, 8)


func _new_item(entity: EntityState) -> Item:
	var item: Item = Item.new()
	item.def_id = entity.def_id
	item.base = entity.position.round()
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	var def: ItemDef = ContentDB.item(entity.def_id)
	if def == null:
		push_warning("GroundItemsView: unknown item %s" % entity.def_id)
	else:
		sprite.texture = UiAssets.item_icon(def.icon)
	# Task 23c: a small ground shadow behind the icon, on the sprite's position (not its
	# offset), so it stays on the ground while the icon bobs and hops.
	sprite.add_child(DropShadow.create_behind(DropShadow.ITEM_SIZE, DropShadow.ITEM_OFFSET_Y))
	add_child(sprite)
	item.sprite = sprite
	_place(item)
	return item
