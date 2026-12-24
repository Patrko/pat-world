class_name WastesFx
extends Node
## What the Ember Wastes, their enemies, the dragon and the status effects show in the world
## (SPEC 11.6, 11.7), for every player, from the state and GameServer events. It owns the
## pools and routes the events; the parts are WastesAmbience (the land), DangerAreas and
## FallingFire (what will hurt), BurningGroundView, StatusOverlays (effects on bodies),
## HeatEdge, and DragonView, which calls the dragon_* functions here. main.gd calls update()
## once per frame after the other views, and resync() when the state is another object.
## View only: never changes the state.

const VIEW_MARGIN: float = 48.0
const DRAGON: StringName = &"dragon"
const FIRE: Color = Color("ff8a1f")
const FIRES: Array[Color] = [Color("f0501e"), Color("ff8a1f"), Color("ffb43c"), Color("fff0a0")]
const DUST: Color = Color("8a8089")
const VENOM: Color = Color("8fe05a")
const SHADOW: Color = Color("6a4a9a")
const GOLD: Color = Color("ffd23f")
const CREAM: Color = Color("fff6e0")
const BREATH_FLAMES: int = 30
const BREATH_SECONDS: float = 0.42
## Shakes reach this far from where something heavy lands.
const SHAKE_REACH: float = 220.0
const IMP_FIRE: StringName = &"imp_fire"
const FIRE_KINDS: Array[StringName] = [&"fire_slime", &"ember_imp", &"lava_golem"]
## So many of them shine at night.
const GLOWING_MAX: int = 3
const ARMOR: StringName = &"dragon_armor"
const ARMOR_SPARKS: float = 2.2

var feedback: WorldFeedback = null
var combat: CombatViews = null
var animals: AnimalsView = null
var others: RemotePlayersView = null
var shake: ScreenShake = null
## Shaded: prints, cracks, rings of dust.
var ground: FxCanvas = null
## Shaded: smoke and ash in the air.
var air: FxCanvas = null
## Unshaded: everything that burns.
var flames: FxCanvas = null
var sparks: ChipParticles = null
var dust: ChipParticles = null
var lights: FxLights = null
## Lights that are always there (lava), apart so that a fight cannot take them.
var ambient_lights: FxLights = null
var danger: DangerAreas = null
var falling: FallingFire = null
var burning: BurningGroundView = null
var statuses: StatusOverlays = null
var ambience: WastesAmbience = null
var heat_edge: HeatEdge = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Microseconds of the last update().
var update_usec: int = 0

var _view_rect: Rect2 = Rect2()
var _looked_tick: int = -1
var _dragons: Array[EntityState] = []
## Creatures of fire on the screen, up to GLOWING_MAX.
var _glowing: Array[EntityState] = []
## Fire of the imps in the air: entity id -> where it was last.
var _shots: Dictionary[int, Vector2] = {}


func _init() -> void:
	name = "WastesFx"
	rng.seed = 1106


func setup(p_feedback: WorldFeedback, p_combat: CombatViews, p_animals: AnimalsView, p_others: RemotePlayersView) -> void:
	feedback = p_feedback
	combat = p_combat
	animals = p_animals
	others = p_others
	shake = combat.shake
	combat.enemies.wastes_fx = self
	var world_view: WorldView = feedback.world_view
	ambience = WastesAmbience.new()
	add_child(ambience)
	ambience.setup(self, world_view)
	ground = FxCanvas.new(96)
	ground.name = "WastesGround"
	burning = BurningGroundView.new()
	lights = FxLights.new()
	ambient_lights = FxLights.new()
	danger = DangerAreas.new()
	for node: Node in [ambient_lights.glow_root, lights.glow_root, ground, burning, danger]:
		world_view.add_child(node)
		world_view.move_child(node, world_view.entities_root.get_index())
	# The land has its own glow (LavaGlow).
	ambient_lights.glow_root.visible = false
	var top: Node2D = feedback.fx_layer
	air = FxCanvas.new(96)
	air.name = "WastesAir"
	flames = FxCanvas.new(192, true)
	flames.name = "WastesFlames"
	dust = ChipParticles.new(128)
	dust.name = "WastesDust"
	sparks = ChipParticles.new(320, true)
	sparks.name = "WastesSparks"
	falling = FallingFire.new()
	for node: Node in [air, dust, falling, flames, sparks, lights, ambient_lights]:
		top.add_child(node)
	dust.set_process(false)
	sparks.set_process(false)
	statuses = StatusOverlays.new(self)
	heat_edge = HeatEdge.new()
	add_child(heat_edge)


func _ready() -> void:
	GameServer.event.connect(_on_event)
	if feedback != null and feedback.player_view != null:
		feedback.player_view.stepped.connect(_on_stepped)
	if others != null:
		others.stepped.connect(_on_other_stepped)


func _exit_tree() -> void:
	EffectHits.now = &""
	if GameServer.event.is_connected(_on_event):
		GameServer.event.disconnect(_on_event)


## Ends what was going on: GameServer.state is another object now. What it announces (areas,
## fires, effects) shows again with the next update().
func resync() -> void:
	for canvas: FxCanvas in [ground, air, flames]:
		canvas.clear()
	lights.clear()
	ambient_lights.clear()
	danger.clear()
	statuses.clear()
	_shots.clear()
	_dragons.clear()
	_glowing.clear()
	_looked_tick = -1
	ambience.rebuild(feedback.world_view.map)


func update(state: GameState, delta: float) -> void:
	if state == null or feedback == null:
		return
	var start: int = Time.get_ticks_usec()
	var view: Rect2 = feedback.view_rect()
	_view_rect = view.grow(VIEW_MARGIN)
	var darkness: float = LightLayer.darkness_at(float(state.clock.tick_in_day))
	if state.tick != _looked_tick:
		_looked_tick = state.tick
		_look(state)
	var areas: Array[DangerRules.Area] = DangerRules.strikes(state, GameServer.tick_fraction())
	for dragon: EntityState in _dragons:
		areas.append_array(DangerRules.areas_of(dragon, state.tick, GameServer.tick_fraction()))
	danger.update(areas, delta)
	falling.update(areas, delta)
	burning.update(state, _view_rect, delta)
	statuses.update(state, delta)
	ambience.update(state, view, darkness, delta)
	_armor_sparks(state, delta)
	heat_edge.update(Heat.is_hot(state, feedback.player_id), delta)
	if darkness > 0.0:
		_hold_lights(state, areas)
	ground.advance(delta)
	air.advance(delta)
	flames.advance(delta)
	dust.advance(delta)
	sparks.advance(delta)
	lights.advance(delta, darkness)
	ambient_lights.advance(delta, darkness)
	update_usec = Time.get_ticks_usec() - start


# --- Helpers for the parts -----------------------------------------------------------

func is_near(at: Vector2, margin: float = 0.0) -> bool:
	return _view_rect.grow(margin).has_point(at)


func view_of(id: int) -> PlayerView:
	if feedback.player_view != null and id == feedback.player_view.shown_player_id():
		return feedback.player_view
	return others.view_of(id) if others != null else null


func body_of(id: int) -> Node2D:
	var enemy: Node2D = combat.enemies.view_of(id)
	if enemy != null:
		return enemy
	return animals.view_of(id) if animals != null else null


func scatter(px: float) -> Vector2:
	return Vector2(rng.randf_range(-px, px), rng.randf_range(-px, px))


## `count` glowing pixels thrown from `at`, up to `speed` px a second.
func burst(at: Vector2, count: int, speed: float, life: float = 0.6, gravity: float = 60.0) -> void:
	for i: int in count:
		var way: Vector2 = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, 1.0) * speed
		sparks.spawn(at + way * 0.03, way * Vector2(1.0, 0.7) + Vector2(0, -speed * 0.35), life * rng.randf_range(0.6, 1.2), gravity,
				at.y + rng.randf_range(4.0, 14.0), FIRES[rng.randi() % FIRES.size()], Vector2.ONE * (2.0 if i % 4 == 0 else 1.0))


func dust_ring(at: Vector2, radius: float, count: int) -> void:
	for i: int in count:
		var way: Vector2 = Vector2.from_angle(TAU * (float(i) + rng.randf()) / float(count))
		var puff: FxCanvas.Item = air.strip(WorldFeedback.DUST_FX, at + way * radius * Vector2(1.0, 0.7), rng.randf() * 0.08)
		if puff != null:
			puff.velocity = way * 26.0
			puff.color = Color("c4b8b8")


func shake_at(at: Vector2, pixels: int, seconds: float, reach: float = SHAKE_REACH) -> void:
	var distance: float = feedback.feet_of(feedback.player_id).distance_to(at)
	if distance < reach:
		shake.start(maxi(ceili(float(pixels) * (1.0 - distance / reach)), 1), seconds)


# --- Each frame ----------------------------------------------------------------------

## Once per tick: who matters here.
func _look(state: GameState) -> void:
	_dragons.clear()
	_glowing.clear()
	var flying: Dictionary[int, Vector2] = {}
	for id: int in state.entities:
		var entity: EntityState = state.entities[id]
		if entity.kind == EntityState.KIND_PROJECTILE:
			if entity.def_id == IMP_FIRE:
				flying[id] = entity.position
		elif entity.kind == EntityState.KIND_ENEMY and DangerRules.is_dragon(entity):
			_dragons.append(entity)
		elif entity.kind == EntityState.KIND_ENEMY and _glowing.size() < GLOWING_MAX and FIRE_KINDS.has(entity.def_id) \
				and is_near(entity.position):
			_glowing.append(entity)
	for id: int in _shots:
		if not flying.has(id) and is_near(_shots[id]):
			var at: Vector2 = _shots[id] + Vector2(0, -ProjectileView.LIFT_PX)
			burst(at, 8, 46.0, 0.35)
			flames.ring(at, 2.0, 9.0, FIRE, 1.0, 0.18)
			lights.flash(at, FxLights.SMALL, FIRE, 0.25)
	_shots = flying


func _hold_lights(state: GameState, areas: Array[DangerRules.Area]) -> void:
	var middles: Array[Vector2] = burning.centers()
	for i: int in middles.size():
		lights.hold(-8000 - i, middles[i], FxLights.LARGE if middles[i].distance_to(_view_rect.get_center()) < 200.0
				else FxLights.MIDDLE, FIRE, 0.75)
	for i: int in mini(statuses.burning_at.size(), 2):
		lights.hold(-8100 - i, statuses.burning_at[i] + Vector2(0, -8), FxLights.SMALL, FIRE, 0.8)
	for enemy: EntityState in _glowing:
		var view: EnemyView = combat.enemies.view_of(enemy.id)
		if view != null:
			ambient_lights.hold(enemy.id, view.position + Vector2(0, -6),
					FxLights.MIDDLE if enemy.def_id == &"lava_golem" else FxLights.SMALL, FIRE, 0.5)
	var held: int = 0
	for id: int in _shots:
		if held < 2 and state.entities.has(id) and is_near(_shots[id]):
			lights.hold(id, _shots[id], FxLights.SMALL, FIRE, 0.8)
			held += 1
	held = 0
	for area: DangerRules.Area in areas:
		if held < 2 and area.is_falling and area.seconds_left < 0.4:
			lights.hold(area.key.x * 7919 + area.key.y, area.center, FxLights.MIDDLE, FIRE, 1.0 - area.seconds_left * 2.0)
			held += 1


## Who wears dragon armour glows a little: an ember now and then.
func _armor_sparks(state: GameState, delta: float) -> void:
	for id: int in state.players:
		var player: PlayerState = state.players[id]
		if player.fainted or player.equipment.get(&"armor", &"") != ARMOR or rng.randf() >= delta * ARMOR_SPARKS \
				or Stealth.is_invisible(player):
			continue
		var view: PlayerView = view_of(id)
		if view != null and is_near(view.position):
			sparks.spawn(view.position + Vector2(rng.randf_range(-6, 6), rng.randf_range(-14, -6)),
					Vector2(rng.randf_range(-4, 4), rng.randf_range(-16, -9)), rng.randf_range(0.6, 1.1), 0.0,
					ChipParticles.NO_FLOOR, FIRES[1 + rng.randi() % 3])


# --- The dragon (called by DragonView) -------------------------------------------------

## A phase begins, it wakes or it called its helpers.
func dragon_roars(view: DragonView, _phase: int) -> void:
	var mouth: Vector2 = view.mouth()
	shake_at(view.position, 3, 0.5, 320.0)
	for i: int in 3:
		flames.ring(mouth, 6.0, 46.0 + 14.0 * float(i), CREAM if i == 0 else FIRE, 1.0, 0.45, 0.13 * float(i), 14)
	burst(view.position + Vector2(0, -16), 26, 80.0, 0.9, 30.0)
	lights.flash(view.position, FxLights.LARGE, FIRE, 0.9)


func dragon_spits(view: DragonView) -> void:
	var mouth: Vector2 = view.mouth()
	burst(mouth, 6, 40.0, 0.3)
	var ball: FxCanvas.Item = flames.part(&"fire_breath", mouth, 0, 5, 0.35)
	if ball != null:
		ball.velocity = Vector2(0, -170)
	lights.flash(view.position, FxLights.MIDDLE, FIRE, 0.3)


func dragon_snores(view: DragonView) -> void:
	var puff: FxCanvas.Item = air.strip(WorldFeedback.DUST_FX, view.position + Vector2(-14, -8), 0.0, 8.0)
	if puff != null:
		puff.velocity = Vector2(-5, -12)
		puff.color = Color(0.5, 0.47, 0.52, 0.8)
	sparks.spawn(view.position + Vector2(-14, -8), Vector2(-4, -14), 1.0, 0.0, ChipParticles.NO_FLOOR, FIRE)


func dragon_burns_out(view: DragonView) -> void:
	var at: Vector2 = view.position + Vector2(rng.randf_range(-18, 18), rng.randf_range(-30, -4))
	flames.strip(&"fireball_hit", at, 0.0, 18.0)
	burst(at, 8, 60.0)
	shake_at(view.position, 2, 0.2)
	lights.flash(at, FxLights.LARGE, FIRE, 0.4)


## The last of it: its loot flies out.
func dragon_bursts(view: DragonView) -> void:
	var at: Vector2 = view.position + Vector2(0, -8)
	for i: int in 3:
		flames.ring(at, 8.0, 40.0 + 24.0 * float(i), GOLD if i != 1 else CREAM, 2.0, 0.6, 0.1 * float(i))
	burst(at, 60, 130.0, 1.2, 110.0)
	for i: int in 30:
		var way: Vector2 = Vector2.from_angle(-PI * (0.1 + 0.8 * rng.randf())) * rng.randf_range(60.0, 130.0)
		sparks.spawn(at, way, rng.randf_range(0.8, 1.4), 190.0, view.position.y + rng.randf_range(-6, 16), GOLD if i % 3 != 0 else CREAM,
				Vector2(2, 2))
	air.strip(&"spawn_smoke", view.position)
	dust_ring(view.position, 18.0, 12)
	shake_at(view.position, 5, 0.6, 360.0)
	lights.flash(at, FxLights.LARGE, GOLD, 1.2)


# --- Events --------------------------------------------------------------------------

func _on_stepped(feet: Vector2) -> void:
	ambience.step(GameServer.state, feedback.player_id, feet)


func _on_other_stepped(id: int, feet: Vector2) -> void:
	ambience.step(GameServer.state, id, feet)


func _on_event(e: GameEvent) -> void:
	EffectHits.note(e)
	if feedback == null or GameServer.state == null:
		return
	var at: Vector2 = _vector(e.data.get("position"))
	match e.type:
		&"enemy_attacked":
			var enemy: EntityState = GameServer.state.entities.get(SerialUtil.to_int(e.data.get("entity_id"), 0), null)
			if enemy != null and is_near(enemy.position, 120.0):
				_strike(enemy, SerialUtil.to_string_name(e.data.get("attack_id")))
		&"fireball_landed":
			if at.is_finite() and is_near(at):
				_ball_lands(at)
		&"ground_ignited":
			_ignited(SerialUtil.to_array(e.data.get("tiles")))
		&"enemy_blinked":
			for place: Vector2 in [_vector(e.data.get("from")), at]:
				if place.is_finite() and is_near(place):
					flames.strip(&"shadow_smoke", place + Vector2(0, -4))
					burst(place + Vector2(0, -8), 6, 34.0, 0.4)
			var blinker: EnemyView = combat.enemies.view_of(SerialUtil.to_int(e.data.get("entity_id"), 0))
			if blinker != null and at.is_finite():
				blinker.snap(at)
		&"enemy_split":
			if at.is_finite() and is_near(at):
				burst(at + Vector2(0, -5), 22, 80.0, 0.6, 140.0)
				flames.ring(at + Vector2(0, -4), 3.0, 16.0, FIRE, 1.0, 0.22)
				lights.flash(at, FxLights.MIDDLE, FIRE, 0.35)
		&"enemy_spawned":
			_helper_comes(SerialUtil.to_int(e.data.get("entity_id"), 0), at)
		&"enemy_killed":
			var kind: StringName = SerialUtil.to_string_name(e.data.get("def_id"))
			if at.is_finite() and is_near(at):
				if FIRE_KINDS.has(kind):
					burst(at + Vector2(0, -8), 34 if kind == &"lava_golem" else 14, 70.0, 0.7, 120.0)
					lights.flash(at, FxLights.MIDDLE, FIRE, 0.4)
				elif kind == &"ash_wraith":
					flames.strip(&"shadow_smoke", at)
		&"effect_started":
			_effect_starts(e)


## The strike of an enemy of the wastes.
func _strike(enemy: EntityState, attack_id: StringName) -> void:
	var center: Vector2 = Enemies.body_center(enemy)
	var aim: Vector2 = EnemyAI.aim_of(enemy)
	match enemy.def_id:
		DRAGON:
			_dragon_strikes(enemy, attack_id, center, aim)
		&"lava_golem":
			if attack_id == &"quake":
				ground.strip(&"quake", center)
				ground.cracks(center, 40.0, Color("2c1a1a"), 1.6)
				burst(center, 26, 100.0, 0.6, 120.0)
				dust_ring(center, 26.0, 8)
				lights.flash(center, FxLights.LARGE, FIRE, 0.5)
				shake_at(center, 3, 0.3)
			else:
				var hit: Vector2 = center + aim * 16.0
				ground.cracks(hit, 14.0, Color("2c1a1a"), 1.2)
				burst(hit, 10, 60.0, 0.4, 120.0)
				dust_ring(hit, 8.0, 5)
				shake_at(center, 2, 0.15, 120.0)
		&"ember_imp":
			burst(center + aim * 8.0 + Vector2(0, -8), 5, 36.0, 0.3)
		&"fire_slime":
			burst(center, 5, 40.0, 0.35)
		&"scorpion":
			for i: int in 5:
				dust.spawn(center + aim * 9.0 + Vector2(0, -4), scatter(34.0) + aim * 20.0, 0.35, 120.0, center.y + 6.0, VENOM)
		&"ash_wraith":
			flames.strip(&"shadow_smoke", center + aim * 10.0)


func _dragon_strikes(dragon: EntityState, attack_id: StringName, center: Vector2, aim: Vector2) -> void:
	var def: EnemyDef = Enemies.def_of(dragon)
	var attack: Dictionary = DragonSystem.attack_of(def, attack_id)
	var reach: float = EnemyDef.attack_range(attack)
	var arc: float = EnemyDef.attack_arc_degrees(attack)
	var view: DragonView = combat.enemies.view_of(dragon.id) as DragonView
	match attack_id:
		DragonSystem.CLAW:
			for i: int in 3:
				ArcFlash.swing(feedback.fx_layer, center, aim, arc * (0.9 - 0.12 * float(i)), reach - 9.0 * float(i),
						CREAM if i == 0 else GOLD, 2.0, 0.22)
			dust_ring(center + aim * reach * 0.6, 8.0, 5)
			shake_at(center, 2, 0.15)
		DragonSystem.TAIL:
			ArcFlash.ring(feedback.fx_layer, center, 14.0, reach, CREAM, 2.0, 0.24)
			dust_ring(center, reach * 0.7, 12)
			shake_at(center, 3, 0.25)
		DragonSystem.BREATH:
			var mouth: Vector2 = view.mouth() if view != null else center
			for i: int in BREATH_FLAMES:
				var way: Vector2 = aim.rotated(deg_to_rad(arc * 0.5) * rng.randf_range(-0.95, 0.95))
				var goal: Vector2 = center + way * reach * rng.randf_range(0.65, 0.98)
				var flame: FxCanvas.Item = flames.strip(&"fire_breath", mouth, BREATH_SECONDS * float(i) / float(BREATH_FLAMES))
				if flame != null:
					flame.velocity = (goal - mouth) / flame.life
			burst(mouth + aim * 20.0, 30, 130.0, 0.6, 20.0)
			lights.flash(center + aim * 30.0, FxLights.LARGE, FIRE, 0.7)
			lights.flash(center + aim * 74.0, FxLights.LARGE, FIRE, 0.8)
			shake_at(center, 2, 0.4)
		DragonSystem.SHOCKWAVE:
			ground.strip(&"shock_wave", center)
			ground.cracks(center, 46.0, Color("1a1230"), 2.4)
			ground.ring(center, 10.0, reach, CREAM, 2.0, 0.3)
			dust_ring(center, 30.0, 14)
			burst(center, 24, 110.0, 0.6, 120.0)
			lights.flash(center, FxLights.LARGE, FIRE, 0.5)
			shake_at(center, 5, 0.45, 320.0)


func _ball_lands(at: Vector2) -> void:
	flames.strip(&"fireball_hit", at)
	burst(at, 14, 90.0, 0.55, 140.0)
	dust_ring(at, 12.0, 4)
	ground.decal(&"crater", 1, at, 2.5, 0.4)
	lights.flash(at, FxLights.LARGE, FIRE, 0.45)
	shake_at(at, 3, 0.2, 130.0)


func _ignited(tiles: Array) -> void:
	for i: int in mini(tiles.size(), 12):
		if tiles[i] is Vector2i:
			var at: Vector2 = WorldFeedback.tile_center(tiles[i])
			if is_near(at):
				burst(at + scatter(5.0), 2, 24.0, 0.5, -10.0)


func _helper_comes(id: int, at: Vector2) -> void:
	var enemy: EntityState = GameServer.state.entities.get(id, null)
	if enemy == null or not at.is_finite() or not Enemies.is_minor(enemy) or enemy.def_id == &"fire_slime":
		return
	for dragon: EntityState in _dragons:
		if dragon.position.distance_to(at) < 90.0:
			air.strip(&"spawn_smoke", at)
			burst(at + Vector2(0, -8), 10, 50.0, 0.6)
			var view: DragonView = combat.enemies.view_of(dragon.id) as DragonView
			if view != null:
				view.roar_soon()
			return


func _effect_starts(e: GameEvent) -> void:
	var id: int = SerialUtil.to_int(e.data.get("entity_id"), 0)
	var body: Node2D = body_of(id) if id != 0 else view_of(e.player_id)
	if body == null or not is_near(body.position):
		return
	var at: Vector2 = body.position + Vector2(0, -9)
	match SerialUtil.to_string_name(e.data.get("effect")):
		StatusEffects.BURNING:
			burst(at, 8, 40.0, 0.5, 0.0)
		StatusEffects.FROZEN:
			for i: int in 8:
				dust.spawn(at, scatter(44.0) + Vector2(0, -20), 0.45, 160.0, body.position.y, Color("e4f0ff") if i % 2 == 0 else Color("6fd0ff"))
		StatusEffects.POISONED:
			for i: int in 6:
				dust.spawn(at, scatter(26.0) + Vector2(0, -16), 0.5, 40.0, body.position.y, VENOM)


static func _vector(value: Variant) -> Vector2:
	return value if value is Vector2 else Vector2.INF
