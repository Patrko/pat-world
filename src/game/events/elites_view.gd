class_name ElitesView
extends RefCounted
## The elite enemies on the map (SPEC 11.7): gives every EnemyView of one its EliteLook, read
## from the state, so it is right after loading or joining. Swift ones leave a trail, coins
## glitter off a golden one, a vampire's healing shows in green, and enemies that leave by
## themselves go up in smoke or in a puff. NameLayout keeps their names apart. View only.

const HEAL_COLOR: Color = Color("5de05a")
const TRAIL_SECONDS: float = 0.07
const TRAIL_LIFE: float = 0.32
const GLITTER_SECONDS: float = 0.14
const GOLD: Array[Color] = [Color("ffd23f"), Color("fff2be"), Color("ffa62b")]
const SMOKE_FX: StringName = &"shadow_smoke"
const ARRIVE_FX: StringName = &"spawn_smoke"
const PUFF_FX: StringName = &"dust_puff"
const DESPAWN_LOST: String = "lost"
const MARGIN: float = 32.0

var enemies: EnemiesView = null
var numbers: DamageNumbers = null
var fx_parent: Node2D = null
var ghosts: BodyGhosts = BodyGhosts.new()
var glitter: ChipParticles = null
## The part of the world on the screen.
var view: Rect2 = Rect2()

## Tint of the rings (unshaded).
var shine: Color = Color.WHITE

var names: NameLayout = NameLayout.new()

var _looks: Dictionary[int, EliteLook] = {}
var _tick: int = -1
var _trail_wait: float = 0.0
var _glitter_wait: float = 0.0
var _last_at: Dictionary[int, Vector2] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## The trails go into `ground` before its child `before`.
func setup(p_enemies: EnemiesView, p_numbers: DamageNumbers, p_fx_parent: Node2D, ground: Node, before: Node) -> void:
	enemies = p_enemies
	numbers = p_numbers
	fx_parent = p_fx_parent
	ground.add_child(ghosts)
	ground.move_child(ghosts, before.get_index())
	glitter = ChipParticles.new(48, true)
	glitter.name = "Glitter"
	glitter.z_index = 1
	fx_parent.add_child(glitter)
	# update() moves them.
	glitter.set_process(false)


func update(state: GameState, p_view: Rect2, delta: float) -> void:
	view = p_view.grow(MARGIN)
	if state.tick != _tick:
		_tick = state.tick
		_dress(state)
	_prune()
	for id: int in _looks:
		_looks[id].set_shine(shine)
	ghosts.advance(delta)
	glitter.advance(delta)
	_trail_wait -= delta
	_glitter_wait -= delta
	if _looks.is_empty() or (_trail_wait > 0.0 and _glitter_wait > 0.0):
		return
	var trails: bool = _trail_wait <= 0.0
	var glitters: bool = _glitter_wait <= 0.0
	if trails:
		_trail_wait = TRAIL_SECONDS
	if glitters:
		_glitter_wait = GLITTER_SECONDS
	for id: int in _looks:
		var body: EnemyView = _looks[id].view
		if body.is_dying() or not view.has_point(body.position):
			continue
		if trails and _looks[id].power == Elites.SWIFT:
			if _last_at.get(id, body.position) != body.position:
				ghosts.add(body.visual, _last_at[id], Color(EliteLooks.tint(Elites.SWIFT), 0.5), TRAIL_LIFE)
			_last_at[id] = body.position
		if glitters and _looks[id].power == Elites.GOLDEN:
			sprinkle(body.body_center(), 1)


func has_names() -> bool:
	return not _looks.is_empty()


## Places the names, after the camera and the HUD: the enemies nearest to `player_at` (world)
## first, on a screen of `screen` px, clear of `taken` (screen). `to_screen`: the camera.
func place_names(player_at: Vector2, to_screen: Transform2D, screen: Vector2, taken: Array[Rect2i],
		delta: float) -> void:
	var to_world: Transform2D = to_screen.affine_inverse()
	var seen: Rect2 = to_world * Rect2(Vector2.ZERO, screen)
	var used: Array[Rect2] = []
	for rect: Rect2i in taken:
		used.append(to_world * Rect2(rect))
	var wanted: Array[NameLayout.Name] = []
	var looks: Array[EliteLook] = []
	for look: EliteLook in _looks.values():
		var label: NameLayout.Name = look.label
		var feet: Vector2 = look.view.position
		if look.has_name and seen.has_point(feet + look.middle):
			label.box = Rect2(feet + look.name_corner, label.box.size)
			label.distance = player_at.distance_to(feet)
			wanted.append(label)
			looks.append(look)
		elif label.is_shown:
			look.hide_name()
	names.place(wanted, to_world * Rect2(Vector2.ZERO, screen).grow(-NameLayout.MARGIN), used, delta)
	for look: EliteLook in looks:
		look.show_name()


func look_of(entity_id: int) -> EliteLook:
	return _looks.get(entity_id, null)


func resync() -> void:
	names.clear()
	_tick = -1


func on_event(e: GameEvent, state: GameState) -> void:
	match e.type:
		&"enemy_healed":
			var healed: EnemyView = _view_in(e)
			if healed != null and numbers != null and numbers.show_damage:
				numbers.add_text("+%d" % SerialUtil.to_int(e.data.get("amount"), 0), HEAL_COLOR, healed.number_anchor(),
						DamageNumbers.LIFE_SECONDS, DamageNumbers.RISE_PX)
		&"enemy_despawned":
			var gone: EnemyView = _view_in(e)
			if gone != null and view.has_point(gone.position):
				_leave(gone, str(e.data.get("reason")))
		&"enemy_spawned":
			var entity: EntityState = state.entities.get(SerialUtil.to_int(e.data.get("entity_id"), 0), null)
			if state.world.events.moon_active and entity != null and view.has_point(entity.position):
				FxStrip.spawn(fx_parent, ARRIVE_FX, entity.position)


func _leave(body: EnemyView, reason: String) -> void:
	match reason:
		BloodMoon.DESPAWN_SMOKE, DESPAWN_LOST:
			ghosts.add(body.visual, body.position, Color.WHITE, 0.25)
			FxStrip.spawn(fx_parent, SMOKE_FX, body.position)
		Elites.DESPAWN_ESCAPED:
			ghosts.add(body.visual, body.position, Color.WHITE, 0.25)
			FxStrip.spawn(fx_parent, PUFF_FX, body.position - Vector2(0, 4))
			FxStrip.spawn(fx_parent, PUFF_FX, body.position - Vector2(6, 9))
			sprinkle(body.body_center(), 10)


## Forgets the ones whose view is gone or was made anew.
func _prune() -> void:
	for id: int in _looks.keys():
		if not is_instance_valid(_looks[id]) or enemies.view_of(id) != _looks[id].view:
			_looks.erase(id)
			_last_at.erase(id)


func _dress(state: GameState) -> void:
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind != EntityState.KIND_ENEMY or _looks.has(id) or not EliteLooks.has(Elites.power_of(entity)):
			continue
		var body: EnemyView = enemies.view_of(id)
		if body == null or body.is_dying():
			continue
		var look: EliteLook = EliteLook.new()
		look.setup(body, entity)
		_looks[id] = look


func _view_in(e: GameEvent) -> EnemyView:
	return enemies.view_of(SerialUtil.to_int(e.data.get("entity_id"), 0))


## Gold flakes that jump off a body.
func sprinkle(at: Vector2, count: int) -> void:
	for i: int in count:
		var way: Vector2 = Vector2(_rng.randf_range(-26, 26), _rng.randf_range(-46, -20))
		glitter.spawn(at + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-4, 6)), way, _rng.randf_range(0.4, 0.8), 130.0,
				at.y + 10.0, GOLD[_rng.randi() % GOLD.size()])
