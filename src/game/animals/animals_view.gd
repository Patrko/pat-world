class_name AnimalsView
extends Node2D
## Draws every animal (EntityState.KIND_ANIMAL) as an AnimalView, wild ones, farm animals and
## pets, and shows what happens to them (SPEC 11.3). Views come and go with GameState.entities,
## compared once per tick (sync()), as EnemiesView does. Put it as the FIRST child of
## WorldView.entities_root (y-sort enabled), so that somebody who gets off a horse stands in
## front of it. View only.
##
## - Animals off the screen (SCREEN_MARGIN_PX around the camera's view) are not drawn or
##   animated; their state still comes in.
## - A ridden one is drawn by its rider's PlayerView (MountRig); this view tells it where the
##   horse stood and takes it back where the rider got off.
## - Events come on GameServer.event (on_event(), called directly by tests). The ones about an
##   animal that has no view yet (it was born or tamed in this tick) wait for the next sync().
##   Hits, attacks and deaths of a view that is gone show nothing.
## - What it likes (`animal_looked`) is only for the player who looked.
##
## bounds_of() gives TargetOutline the drawn body (also of a horse under its rider, and of an
## enemy that can be tamed).

const SCREEN_MARGIN_PX: float = 48.0
const HEARTS_SECONDS: float = 2.0
const FOOD_SECONDS: float = 2.6
const EMOTE_SECONDS: float = 1.4
## Events about one animal that also mean something when its view comes with the next sync().
const LATE_EVENTS: Array[StringName] = [&"animal_tamed", &"animal_born", &"animal_fed"]
## A fighter with at least this reach spits fire instead of biting.
const FIRE_RANGE_PX: float = 24.0
const FIRE_CHIPS: int = 9
const FIRE_SPEED: float = 170.0

## Damage numbers (null = none).
var numbers: DamageNumbers = null
## Hit sparks, dust and hearts go here (null = this node).
var fx_parent: Node = null
## Chips and flying items (null = none).
var feedback: WorldFeedback = null
var enemies: EnemiesView = null
var player_view: PlayerView = null
var others: RemotePlayersView = null
var player_id: int = GameServer.local_player_id
## The camera whose view decides what is on the screen (null = everything is).
var camera: Camera2D = null

var _views: Dictionary[int, AnimalView] = {}
var _synced_tick: int = -1
var _late: Array[GameEvent] = []


func _init() -> void:
	name = "Animals"
	y_sort_enabled = true


func _ready() -> void:
	GameServer.event.connect(on_event)


func _exit_tree() -> void:
	if GameServer.event.is_connected(on_event):
		GameServer.event.disconnect(on_event)


## Updates the views to `state` (once per tick; again in the same tick does nothing).
func sync(state: GameState) -> void:
	if state == null or state.tick == _synced_tick:
		return
	_synced_tick = state.tick
	for id: int in _views.keys():
		if Animals.by_id(state, id) == null:
			_views[id].queue_free()
			_views.erase(id)
	var screen: Rect2 = screen_rect()
	for id: int in state.entities:
		var animal: EntityState = state.entities[id]
		if animal.kind != EntityState.KIND_ANIMAL:
			continue
		var view: AnimalView = _views.get(id, null)
		if view == null:
			view = AnimalView.new()
			view.fx_parent = _fx_parent()
			add_child(view)
			view.setup(animal, state.tick)
			_views[id] = view
			view.set_awake(screen.has_point(animal.position))
		else:
			_sync_ride(view, Animals.rider_of(animal))
			view.set_awake(screen.has_point(animal.position))
			view.push_state(animal, state.tick)
		view.set_rider(Animals.rider_of(animal))
	if not _late.is_empty():
		var waiting: Array[GameEvent] = _late
		_late = []
		for e: GameEvent in waiting:
			if _views.has(_entity_of(e)):
				_show_event(e)


## The state is another object now (a co-op resync): as EnemiesView.resync().
func resync(state: GameState) -> void:
	_synced_tick = -1
	_late.clear()
	for id: int in _views.keys():
		var animal: EntityState = Animals.by_id(state, id)
		if animal == null or animal.def_id != _views[id].def_id:
			_views[id].queue_free()
			_views.erase(id)


func count() -> int:
	return _views.size()


func view_of(entity_id: int) -> AnimalView:
	return _views.get(entity_id, null)


## What the camera shows and a margin, in world px; everything without a camera.
func screen_rect() -> Rect2:
	if camera == null or not camera.is_inside_tree():
		return Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9)
	var size: Vector2 = get_viewport_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size * 0.5, size).grow(SCREEN_MARGIN_PX)


## World-px bounds of the drawn body of entity `entity_id` (an animal, a horse with its rider,
## or an enemy that can be tamed); empty when nothing of it is drawn.
func bounds_of(entity_id: int) -> Rect2i:
	var view: AnimalView = _views.get(entity_id, null)
	if view != null and view.is_shown():
		return view.body_bounds()
	if view != null and view.is_ridden():
		var rider: PlayerView = _view_of_player(view.rider)
		if rider != null:
			var art: Rect2i = rider.ride.mount.row_art_rect()
			var up: int = maxi(rider.head_height() + art.position.y, 0)
			return Rect2i(Vector2i(rider.position) + art.position - Vector2i(0, up), art.size + Vector2i(0, up))
	var enemy: EnemyView = enemies.view_of(entity_id) if enemies != null else null
	if enemy != null:
		var body: Rect2i = enemy.visual.row_art_rect()
		return Rect2i(Vector2i(enemy.position) + body.position, body.size)
	return Rect2i()


func on_event(e: GameEvent) -> void:
	var id: int = _entity_of(e)
	if id == 0:
		return
	if _views.has(id):
		_show_event(e)
	elif e.type in LATE_EVENTS:
		_late.append(e)


func _show_event(e: GameEvent) -> void:
	var view: AnimalView = _views[_entity_of(e)]
	match e.type:
		&"animal_hit", &"pet_hit":
			_hit(view, e)
		&"animal_killed":
			_views.erase(view.entity_id)
			view.die()
		&"animal_fed":
			if not SerialUtil.to_bool(e.data.get("tamed"), false):
				view.bubble.show_hearts(SerialUtil.to_int(e.data.get("feedings"), 1),
						AnimalLooks.hearts_needed(ContentDB.animal(view.def_id)), HEARTS_SECONDS)
			else:
				_hearts(view, 2)
		&"animal_tamed":
			# A hatched one never had to be won over.
			if view.def_id != Pets.EGG_ANIMAL:
				var needed: int = AnimalLooks.hearts_needed(ContentDB.animal(view.def_id))
				view.bubble.show_hearts(needed, needed, HEARTS_SECONDS)
			view.hop()
			_hearts(view, 5)
			_strip(&"pickup_sparkle", view, view.body_center())
		&"animal_born":
			view.hop()
			_hearts(view, 3)
			var parents: Array = SerialUtil.to_array(e.data.get("parents"))
			for parent: Variant in parents:
				var other: AnimalView = _views.get(int(parent), null)
				if other != null:
					_hearts(other, 2)
		&"animal_grew_up":
			view.hop()
			_strip(&"pickup_sparkle", view, view.body_center())
		&"animal_saddled":
			view.hop(3.0)
			_strip(EnemyView.DUST_FX, view, view.position - Vector2(0, 3))
			_strip(&"pickup_sparkle", view, view.body_center())
		&"animal_petted":
			view.hop(3.0)
			_hearts(view, 1)
		&"animal_looked":
			if e.player_id == player_id:
				view.bubble.show_item(SerialUtil.to_string_name(e.data.get("food")), FOOD_SECONDS)
		&"animal_product_ready":
			_strip(&"pickup_sparkle", view, view.head_point())
		&"animal_collected":
			view.hop(3.0)
			if feedback != null and e.player_id == player_id:
				feedback.gain_from(view.body_center())
		&"pet_following":
			if SerialUtil.to_bool(e.data.get("following"), false):
				if not view.bubble.is_passing():
					view.bubble.show_emote(&"happy", EMOTE_SECONDS)
					view.hop(3.0)
		&"pet_attacked":
			_attack(view, _vector(e, "aim", Vector2.DOWN))
		&"pet_fell":
			_strip(EnemyView.DUST_FX, view, view.position - Vector2(0, 3))
		&"pet_got_up":
			view.hop()
			_hearts(view, 1)
		&"pet_teleported":
			_strip(EnemyView.DUST_FX, view, view.position - Vector2(0, 4))
			var to: Vector2 = _vector(e, "position", view.position)
			view.snap(to)
			_strip(EnemyView.DUST_FX, view, to - Vector2(0, 4))
		&"mounted":
			var rider: PlayerView = _view_of_player(e.player_id)
			if rider != null:
				rider.note_mount_from(view.position)


func _hit(view: AnimalView, e: GameEvent) -> void:
	view.on_hit(SerialUtil.to_int(e.data.get("hp_left"), 0))
	if not view.is_shown():
		return
	if numbers != null:
		numbers.add_damage(SerialUtil.to_int(e.data.get("damage"), 0), SerialUtil.to_bool(e.data.get("crit"), false),
				view.number_anchor())
	_strip(&"hit_spark", view, view.body_center())


func _attack(view: AnimalView, aim: Vector2) -> void:
	view.attack(aim)
	var def: AnimalDef = ContentDB.animal(view.def_id)
	if feedback == null or def == null or def.fight_range_px < FIRE_RANGE_PX or not view.is_shown():
		return
	var colors: Array = WorldFeedback.CHIP_COLORS[FeedbackRules.CHIP_EMBER]
	var from: Vector2 = view.body_center() + aim * 8.0
	for i: int in FIRE_CHIPS:
		var spread: float = float(i - (FIRE_CHIPS >> 1)) * 0.06
		var color: Color = colors[i % colors.size()]
		feedback.chips.spawn(from, aim.rotated(spread) * (FIRE_SPEED - 14.0 * float(i % 4)),
				def.fight_range_px / FIRE_SPEED + 0.04 * float(i % 3), 0.0, ChipParticles.NO_FLOOR, color,
				Vector2(2, 2) if i % 2 == 0 else Vector2(3, 2))


func _hearts(view: AnimalView, hearts: int) -> void:
	if view.is_shown():
		HeartBurst.spawn(_fx_parent(), view.head_point() - Vector2(0, 2), hearts)


func _strip(fx: StringName, view: AnimalView, at: Vector2) -> void:
	if view.is_shown():
		FxStrip.spawn(_fx_parent(), fx, at)


## Lets go of a horse whose rider got off: it goes on from where the rider showed it.
func _sync_ride(view: AnimalView, rider: int) -> void:
	if not view.is_ridden() or rider != 0:
		return
	var last: PlayerView = _view_of_player(view.rider)
	if last != null and last.position.distance_to(view.authoritative_position()) <= WorldMap.TILE_SIZE * 2.0:
		view.snap(last.position)


func _view_of_player(id: int) -> PlayerView:
	if id == player_id:
		return player_view
	return others.view_of(id) if others != null else null


static func _entity_of(e: GameEvent) -> int:
	return SerialUtil.to_int(e.data.get("entity_id"), 0)


static func _vector(e: GameEvent, key: String, fallback: Vector2) -> Vector2:
	var value: Variant = e.data.get(key)
	return value if value is Vector2 else fallback


func _fx_parent() -> Node:
	return fx_parent if fx_parent != null else self
