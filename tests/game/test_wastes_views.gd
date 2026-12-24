extends TestCase
## How the Ember Wastes, the dragon and the status effects look (SPEC 11.6, 11.7,
## src/game/wastes/): every danger area is drawn as big as the rule that hits and fills up in
## time, for everybody and also after a resync in the middle of the fight; the dragon's poses
## follow its state; overlays on bodies come and go with the effects. Nodes not in the tree,
## driven by hand beside a real simulation.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const NEST: Rect2i = Rect2i(28, 34, 3, 3)
const TICK: float = 0.05
## Pixels a drawn edge may be off the exact one (whole pixels).
const EDGE_PX: float = 1.6

var f: CombatFixture
var dragon: EntityState
var _nodes: Array[Node] = []
var _fx: WastesFx = null
var _view: PlayerView = null
var _others: RemotePlayersView = null
var _combat: CombatViews = null


func before_each() -> void:
	f = CombatFixture.new(3, 60)
	f.state.world.enemy_spawning = false
	f.state.world.map.terrain.fill(Terrain.BASALT)
	f.state.world.map.lairs[WorldGen.LAIR_DRAGON_NEST] = NEST


func after_each() -> void:
	AccessOptions.reduce_flashing = false
	EffectHits.now = &""
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	_fx = null


func _wake_dragon(share: float = 1.0) -> void:
	f.put_player(LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST) - Vector2(0, 130))
	f.player.max_hp = 100000
	f.player.hp = f.player.max_hp
	f.step()
	dragon = LairBoss.living_boss(f.state, &"dragon")
	dragon.hp = roundi(float(Enemies.max_hp(dragon)) * share)
	EnemyAI.set_num(dragon, EnemyAI.KEY_LAST_HP, float(dragon.hp))
	f.engage(dragon)


func _build() -> void:
	var world_view: WorldView = WorldViewScene.instantiate() as WorldView
	world_view.build_world(f.state.world)
	var controller: PlayerController = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = controller
	_view.position = f.player.position
	world_view.entities_root.add_child(_view)
	_others = RemotePlayersView.new()
	_others.own_view = _view
	world_view.entities_root.add_child(_others)
	_combat = CombatViews.new()
	_combat.setup(world_view.entities_root, world_view, _view, null)
	_combat.others = _others
	var feedback: WorldFeedback = WorldFeedback.new()
	feedback.setup(world_view, _view, null, _combat.numbers, null, null)
	feedback.others = _others
	_others.update_views(f.state)
	_fx = WastesFx.new()
	_fx.setup(feedback, _combat, null, _others)
	_nodes.append_array([_fx, feedback, _combat, controller, world_view])
	_combat.enemies.sync(f.state)
	_fx.update(f.state, 0.0)


## One tick: its events go to the views as GameServer sends them, then one frame.
func _tick() -> Array[GameEvent]:
	var events: Array[GameEvent] = f.step()
	for e: GameEvent in events:
		EffectHits.note(e)
		_route(e)
	_frame()
	return events


func _frame(delta: float = TICK) -> void:
	_view.position = f.player.position
	_combat.enemies.sync(f.state)
	_combat.telegraphs.update(f.state, 0.0, delta)
	for child: Node in _combat.enemies.get_children():
		if child is EnemyView and not child.is_queued_for_deletion():
			(child as EnemyView)._process(delta)
			(child as EnemyView).visual.advance(delta)
	_fx.update(f.state, delta)


func _route(e: GameEvent) -> void:
	var id: int = SerialUtil.to_int(e.data.get("entity_id"), 0)
	match e.type:
		&"enemy_windup":
			_combat.enemies.on_enemy_windup(id, e.data["attack_id"], e.data["ticks"])
		&"enemy_attacked":
			_combat.enemies.on_enemy_attacked(id, e.data["attack_id"])
		&"enemy_hit":
			_combat.enemies.on_enemy_hit(e.player_id, id, e.data["damage"], e.data["crit"], e.data["hp_left"])
		&"enemy_killed":
			_combat.enemies.on_enemy_killed(id, e.data["def_id"], e.player_id, 0, Vector2.ZERO)
		&"enemy_state_changed":
			_combat.enemies.on_enemy_state_changed(id, e.data["state"])


func _dragon_view() -> DragonView:
	return _combat.enemies.view_of(dragon.id) as DragonView


## The area announced by `e` among those drawn now.
func _area_of(state: GameState, e: GameEvent) -> DangerRules.Area:
	var best: DangerRules.Area = null
	for area: DangerRules.Area in DangerRules.areas_of(state.entities[e.data["entity_id"]], state.tick, 0.0):
		if area.attack_id == e.data["attack_id"] and area.center.distance_to(e.data["position"]) < 0.01:
			best = area
	return best


# --- Danger areas --------------------------------------------------------------------

## Every pixel in `shape` is one where the rule hits a point, and the other way round.
func _check_shape(shape: PackedVector2Array, e: GameEvent) -> void:
	var center: Vector2 = e.data["position"]
	var radius: float = e.data["radius"]
	var arc: float = e.data["arc_degrees"]
	var direction: Vector2 = e.data["direction"]
	var wrong: int = 0
	var inside: int = 0
	for y: int in range(-int(radius) - 6, int(radius) + 7, 3):
		for x: int in range(-int(radius) - 6, int(radius) + 7, 3):
			var at: Vector2 = center + Vector2(x, y)
			var drawn: bool = Geometry2D.is_point_in_polygon(at, shape)
			var surely: bool = Combat.sector_hits_circle(center, direction, radius - EDGE_PX, arc, at, 0.0)
			var maybe: bool = Combat.sector_hits_circle(center, direction, radius, arc, at, EDGE_PX)
			inside += 1 if drawn else 0
			if (drawn and not maybe) or (not drawn and surely and _off_the_sides(at - center, direction, arc)):
				wrong += 1
	assert_eq(wrong, 0, "%s: drawn and rule differ" % e.data["attack_id"])
	assert_true(inside > 10, "%s covers ground" % e.data["attack_id"])


## Not within EDGE_PX of a straight side of the arc.
func _off_the_sides(at: Vector2, direction: Vector2, arc: float) -> bool:
	if arc >= 360.0:
		return true
	for side: float in [-0.5, 0.5]:
		var edge: Vector2 = direction.rotated(deg_to_rad(arc) * side)
		if at.length() <= EDGE_PX * 2.0 or absf(at.cross(edge)) <= EDGE_PX and at.dot(edge) > 0.0:
			return false
	return true


func test_every_danger_area_is_drawn_as_big_as_the_rule_and_ends_with_the_strike() -> void:
	_wake_dragon(0.6)
	_build()
	var checked: Dictionary[StringName, int] = {}
	## Key -> [tick of the strike, attack].
	var due: Dictionary[Vector3i, int] = {}
	for i: int in 1500:
		if i == 500:
			dragon.hp = roundi(float(Enemies.max_hp(dragon)) * 0.3)
		f.player.hp = f.player.max_hp
		var events: Array[GameEvent] = _tick()
		for e: GameEvent in CombatFixture.of_type(events, &"danger_area"):
			var area: DangerRules.Area = _area_of(f.state, e)
			if not assert_true(area != null, "%s is in the state" % e.data["attack_id"]):
				return
			assert_almost_eq(area.seconds_left, float(e.data["ticks"]) * TICK, 0.001)
			assert_almost_eq(area.progress, 0.0)
			assert_eq([area.radius, area.arc_degrees], [e.data["radius"], e.data["arc_degrees"]])
			due[area.key] = f.state.tick + int(e.data["ticks"])
			if checked.get(e.data["attack_id"], 0) < 4:
				_check_shape(_fx.danger.shape_of(area.key), e)
			checked[e.data["attack_id"]] = checked.get(e.data["attack_id"], 0) + 1
		var shown: Dictionary[Vector3i, bool] = {}
		for area: DangerRules.Area in DangerRules.areas_of(dragon, f.state.tick, 0.0):
			shown[area.key] = true
		assert_eq(_fx.danger.count(), shown.size(), "all of them are drawn")
		for key: Vector3i in due.keys():
			if f.state.tick < due[key]:
				assert_true(shown.has(key), "shown until it hits")
			else:
				assert_false(shown.has(key), "over with the strike")
				due.erase(key)
	for id: StringName in [&"claw", &"tail", &"breath", &"fireball", &"shockwave"]:
		assert_true(checked.has(id), "%s: %s" % [id, checked])


## Lightning, meteors and blasts: the same circles, also for who loads or joins in between.
func test_the_circles_of_strikes_are_drawn_from_the_state() -> void:
	_build()
	var ticks: Dictionary[StringName, int] = {
		Strikes.LIGHTNING: Strikes.LIGHTNING_TICKS, Strikes.METEOR: Meteors.WARN_TICKS, Strikes.BLAST: Elites.BLAST_TICKS}
	var radii: Dictionary[StringName, float] = {
		Strikes.LIGHTNING: Strikes.LIGHTNING_RADIUS_PX, Strikes.METEOR: Meteors.RADIUS_PX, Strikes.BLAST: Elites.BLAST_RADIUS_PX}
	for kind: StringName in Strikes.KINDS:
		f.state.world.events.strikes.clear()
		_frame(1.0)
		_frame(1.0)
		var at: Vector2 = f.player.position + Vector2(90.4, 30.7)
		var e: GameEvent = Strikes.mark(f.state, kind, at, radii[kind], ticks[kind], 10)
		for i: int in 5:
			_tick()
		var areas: Array[DangerRules.Area] = DangerRules.strikes(f.state, 0.0)
		assert_eq([areas.size(), _fx.danger.count(), _fx.falling.count()], [1, 1, 0], String(kind))
		_check_shape(_fx.danger.shape_of(areas[0].key), e)
		assert_true(areas[0].progress > 0.0 and areas[0].progress < 0.5, "%s fills up: %s" % [kind, areas[0].progress])
		var copy: Array[DangerRules.Area] = DangerRules.strikes(f.reloaded(), 0.0)
		assert_eq([copy.size(), copy[0].key, copy[0].radius, copy[0].progress], [1, areas[0].key, areas[0].radius, areas[0].progress])
		_fx.resync()
		assert_eq(_fx.danger.count(), 0)
		_frame(0.0)
		assert_eq(_fx.danger.count(), 1, "there again after a resync")
		var landed: bool = false
		for i: int in ticks[kind] + 2:
			var left: float = 0.0 if landed else DangerRules.strikes(f.state, 0.0)[0].seconds_left
			landed = not CombatFixture.of_type(_tick(), &"strike_landed").is_empty() or landed
			if landed:
				assert_almost_eq(left, TICK, 0.001)
				assert_eq(_fx.danger.count(), 0, "over when it lands")
				break
		assert_true(landed, "%s landed" % kind)


func test_the_outline_follows_a_new_aim() -> void:
	_wake_dragon()
	_build()
	while dragon.ai_state != EnemyAI.STATE_WINDUP:
		_tick()
	EnemyAI.set_vec(dragon, EnemyAI.KEY_AIM, -EnemyAI.aim_of(dragon))
	_frame(0.01)
	var area: DangerRules.Area = DangerRules.areas_of(dragon, f.state.tick, 0.0)[0]
	assert_eq(_fx.danger.shape_of(area.key).slice(1), _moved(DangerRules.outline(area.radius, area.direction, area.arc_degrees),
			area.center.round()).slice(1))


func _moved(shape: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in shape:
		out.append(point + by)
	return out


## What cannot be cut into triangles is not drawn at all.
func test_every_size_and_direction_is_a_proper_shape() -> void:
	var bad: int = 0
	for arc: float in [50.0, 110.0, 130.0, 360.0]:
		for turn: int in 48:
			var way: Vector2 = Vector2.from_angle(TAU * float(turn) / 48.0 + 0.013)
			for reach: int in range(int(DangerAreas.MIN_REACH), 121, 1 if turn < 12 else 4):
				if Geometry2D.triangulate_polygon(DangerRules.outline(float(reach), way, arc)).is_empty():
					bad += 1
	assert_eq(bad, 0)


func test_the_area_fills_up_and_lights_up_at_the_strike() -> void:
	_wake_dragon()
	_build()
	while DangerRules.areas_of(dragon, f.state.tick, 0.0).is_empty():
		_tick()
	var last: float = -1.0
	while _fx.danger.count() > 0:
		var area: DangerRules.Area = DangerRules.areas_of(dragon, f.state.tick, 0.5)[0]
		assert_true(area.progress > last)
		last = area.progress
		_tick()
	assert_true(last > 0.9, "full at the end: %.2f" % last)


func test_who_joins_in_the_middle_sees_the_same() -> void:
	_wake_dragon(0.3)
	_build()
	var seen: int = 0
	for i: int in 700:
		_tick()
		f.player.hp = f.player.max_hp
		if i % 23 != 0:
			continue
		var here: Array[DangerRules.Area] = DangerRules.areas_of(dragon, f.state.tick, 0.0)
		var copy: GameState = f.reloaded()
		var there: Array[DangerRules.Area] = DangerRules.areas_of(copy.entities[dragon.id], copy.tick, 0.0)
		assert_eq(there.size(), here.size())
		for k: int in here.size():
			assert_eq([there[k].key, there[k].progress, there[k].radius], [here[k].key, here[k].progress, here[k].radius])
			seen += 1
	assert_true(seen > 5, "%d areas compared" % seen)


func test_a_resync_in_the_middle_of_the_flight() -> void:
	_wake_dragon(0.3)
	_build()
	while dragon.ai_state != DragonSystem.STATE_FLYING or SerialUtil.to_array(dragon.ai.get(DragonSystem.KEY_MARKS)).size() < 2:
		_tick()
	for i: int in 3:
		_tick()
	var areas: int = _fx.danger.count()
	var height: float = _dragon_view().height
	assert_true(areas >= 2 and height > 40.0, "%d areas, %.0f px up" % [areas, height])
	f.state = f.reloaded()
	f.sim = Simulation.new(f.state)
	f.player = f.state.players[1]
	dragon = f.state.entities[dragon.id]
	_fx.feedback.world_view.rebind(f.state.world)
	_combat.enemies.resync(f.state)
	_fx.resync()
	assert_eq(_fx.danger.count(), 0)
	_frame(0.0)
	assert_eq(_fx.danger.count(), areas, "the same circles again")
	assert_true(absf(_dragon_view().height - height) <= 4.0, "still in the air")
	for i: int in 300:
		_tick()
	assert_true(_fx.danger.count() < 20, "and none stays behind")


func test_two_players_near_the_dragon_both_get_marks() -> void:
	_wake_dragon(0.3)
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position + Vector2(90, 40), 2)
	friend.max_hp = 100000
	friend.hp = friend.max_hp
	_build()
	var at_me: bool = false
	var at_friend: bool = false
	for i: int in 500:
		_tick()
		for area: DangerRules.Area in DangerRules.areas_of(dragon, f.state.tick, 0.0):
			if area.is_falling:
				at_me = at_me or area.center.distance_to(EnemyAI.player_center(f.player)) < 2.0
				at_friend = at_friend or area.center.distance_to(EnemyAI.player_center(friend)) < 2.0
				assert_false(_fx.danger.shape_of(area.key).is_empty())
	assert_true(at_me and at_friend, "one circle under each of them")


# --- The dragon ----------------------------------------------------------------------

func test_the_dragon_sleeps_wakes_flies_and_lands() -> void:
	_wake_dragon(0.3)
	dragon.ai[EnemyAI.KEY_TARGET] = 0.0
	dragon.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_IDLE)
	dragon.ai_state = EnemyAI.STATE_IDLE
	f.put_player(Vector2(100, 100))
	_build()
	_frame()
	assert_true(_dragon_view().is_asleep, "nobody there: asleep")
	assert_eq(_dragon_view().visual.current_animation(), &"death_down")
	f.put_player(LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST) - Vector2(0, 60))
	f.engage(dragon)
	var top: float = 0.0
	var landed: bool = false
	for i: int in 400:
		f.player.hp = f.player.max_hp
		_tick()
		assert_false(_dragon_view().is_asleep)
		top = maxf(top, _dragon_view().height)
		if dragon.ai_state == DragonSystem.STATE_FLYING and i > 60:
			assert_false(_dragon_view().shadow.visible, "its shadow is the big one on the ground")
		landed = landed or (top > 50.0 and _dragon_view().height == 0.0)
	assert_true(top >= DragonView.HIGH_PX, "up in the air")
	assert_true(landed, "and down again")


func test_each_phase_begins_with_a_roar() -> void:
	_wake_dragon()
	_build()
	var roars: Array[int] = []
	_dragon_view().roared.connect(func(now: int) -> void: roars.append(now))
	for share: float in [1.0, 0.6, 0.3]:
		dragon.hp = roundi(float(Enemies.max_hp(dragon)) * share)
		f.player.hp = f.player.max_hp
		for i: int in 60:
			_tick()
	assert_eq(roars, [2, 3] as Array[int])


func test_the_dragon_dies_slowly_and_leaves() -> void:
	_wake_dragon()
	_build()
	var view: DragonView = _dragon_view()
	view.die(true)
	for i: int in 20:
		view._process(TICK)
	assert_false(view.is_queued_for_deletion(), "a second later it still falls")
	for i: int in 40:
		view._process(TICK)
	assert_true(view.is_queued_for_deletion())


func test_phase_marks_on_the_boss_bar() -> void:
	_wake_dragon()
	_build()
	_combat.boss_bar.update_from(f.state, 1, 0.1)
	assert_eq(_combat.boss_bar.phases, [0.66, 0.33] as Array[float])


# --- Enemies -------------------------------------------------------------------------

func test_the_windup_pose_stays_through_a_hit_and_a_stun() -> void:
	f.put_player(Vector2(168, 165))
	_build()
	var golem: EntityState = f.enemy(&"lava_golem", f.center() + Vector2(24, 0))
	f.engage(golem)
	while golem.ai_state != EnemyAI.STATE_WINDUP:
		_tick()
	var view: EnemyView = _combat.enemies.view_of(golem.id)
	assert_true(view.visual.is_winding_up())
	view.on_hit(1, false, golem.hp)
	assert_true(view.visual.is_winding_up(), "a hit does not hide the warning")
	f.state.players[1].hp = 100000
	StatusEffects.apply(golem, StatusEffects.STUNNED, 30)
	for i: int in 25:
		_tick()
		assert_true(view.visual.is_winding_up(), "it waits as long as the rule waits")
	assert_true(_combat.telegraphs.telegraph_of(golem.id) != null)


func test_a_windup_already_running_shows_for_who_joins() -> void:
	f.put_player(Vector2(168, 165))
	var golem: EntityState = f.enemy(&"lava_golem", f.center() + Vector2(24, 0))
	f.engage(golem)
	while golem.ai_state != EnemyAI.STATE_WINDUP or EnemyAI.windup_left_of(golem) > 12:
		f.step()
	_build()
	_frame()
	assert_true(_combat.enemies.view_of(golem.id).visual.is_winding_up())
	var telegraph: Telegraph = _combat.telegraphs.telegraph_of(golem.id)
	if assert_true(telegraph != null):
		assert_true(telegraph.progress > 0.3, "in the middle of it: %.2f" % telegraph.progress)


func test_small_fire_slimes_have_their_own_sheet() -> void:
	_build()
	var small: EntityState = f.enemy(&"fire_slime", f.center() + Vector2(40, 0))
	Enemies.make_minor(small, 5)
	_combat.enemies._synced_tick = -1
	_frame()
	assert_eq(_combat.enemies.view_of(small.id).visual.sheet_id, &"fire_slime_small")


# --- Status effects ------------------------------------------------------------------

func test_overlays_come_and_go_with_the_effects() -> void:
	_build()
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(60, 0))
	var troll: EntityState = f.enemy(&"forest_troll", f.center() + Vector2(100, 0))
	_combat.enemies._synced_tick = -1
	_frame()
	assert_eq(_fx.statuses.count(), 0)
	StatusEffects.apply(f.player, StatusEffects.BURNING, 40)
	StatusEffects.apply(slime, StatusEffects.POISONED, 100)
	StatusEffects.apply(troll, StatusEffects.FROZEN, 100)
	StatusEffects.apply(troll, StatusEffects.WET, 100)
	_frame()
	assert_eq(_fx.statuses.count(), 3)
	assert_eq(_fx.statuses.overlay_of(-1).shown(), [StatusEffects.BURNING] as Array[StringName])
	assert_eq(_fx.statuses.overlay_of(troll.id).shown(), [StatusEffects.FROZEN, StatusEffects.WET] as Array[StringName])
	assert_true(_fx.statuses.overlay_of(troll.id).is_big)
	assert_false(_fx.statuses.overlay_of(slime.id).is_big)
	assert_true(_combat.enemies.view_of(troll.id).visual.is_frozen, "it stands still")
	StatusEffects.clear(troll, StatusEffects.FROZEN)
	_frame()
	assert_false(_combat.enemies.view_of(troll.id).visual.is_frozen)
	assert_eq(_fx.statuses.overlay_of(troll.id).shown(), [StatusEffects.WET] as Array[StringName])
	slime.hp = 0
	slime.effects.clear()
	f.player.effects.clear()
	_frame()
	assert_eq(_fx.statuses.count(), 1, "dead or over: gone at once")
	f.state.entities.erase(troll.id)
	_combat.enemies._synced_tick = -1
	_frame()
	assert_eq(_fx.statuses.count(), 0, "it left: nothing stays")


func test_damage_of_an_effect_is_tinted_and_hurts_quietly() -> void:
	_build()
	var goblin: EntityState = f.enemy(&"goblin", f.center() + Vector2(60, 0))
	_combat.enemies._synced_tick = -1
	_frame()
	EffectHits.note(GameEvent.new(&"enemy_hit", {"effect": StatusEffects.BURNING}))
	_combat.enemies.on_enemy_hit(1, goblin.id, 4, false, goblin.hp - 4)
	var view: EnemyView = _combat.enemies.view_of(goblin.id)
	assert_eq(view.visual.get_action(), &"", "no hurt pose every half second")
	assert_eq(_combat.numbers.entries()[0].color, EffectHits.COLORS[StatusEffects.BURNING])
	EffectHits.note(GameEvent.new(&"enemy_hit", {}))
	_combat.enemies.on_enemy_hit(1, goblin.id, 4, false, goblin.hp - 8)
	assert_eq(view.visual.get_action(), EnemyView.HURT_ACTION)
	assert_eq(_combat.numbers.entries()[1].color, DamageNumbers.WHITE)


func test_burning_ground_is_drawn_until_it_goes_out() -> void:
	_build()
	var tile: Vector2i = WorldMap.world_to_tile(f.player.position)
	BurningGround.ignite(f.state, [tile, tile + Vector2i(1, 0)] as Array[Vector2i], 30)
	_frame()
	assert_eq(_fx.burning.count(), 2)
	assert_eq(_fx.burning.centers().size(), 1, "one light for both")
	for i: int in 32:
		_tick()
	assert_eq(_fx.burning.count(), 0)


# --- The land ------------------------------------------------------------------------

func test_lava_map_knows_what_is_near_lava() -> void:
	var map: WorldMap = f.state.world.map
	map.terrain[20 * map.width + 20] = Terrain.LAVA
	map.terrain[20 * map.width + 21] = Terrain.LAVA
	var lava: LavaMap = LavaMap.new()
	lava.build(map)
	assert_almost_eq(lava.nearness(Vector2i(20, 20)), 1.0)
	assert_true(lava.nearness(Vector2i(22, 20)) > lava.nearness(Vector2i(24, 20)))
	assert_almost_eq(lava.nearness(Vector2i(40, 20)), 0.0)
	assert_eq(lava.groups_in(Rect2(300, 300, 60, 60)).size(), 1)
	assert_eq(lava.groups_in(Rect2(0, 0, 60, 60)).size(), 0)


func test_reduced_flashing_keeps_the_warnings_but_not_the_shimmer() -> void:
	f.state.world.map.terrain[12 * 60 + 12] = Terrain.LAVA
	_wake_dragon()
	f.put_player(Vector2(168, 165))
	_build()
	assert_true(_fx.ambience.shimmer.visible)
	AccessOptions.reduce_flashing = true
	_frame()
	assert_false(_fx.ambience.shimmer.visible)
	f.put_player(LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST) - Vector2(0, 40))
	f.engage(dragon)
	var count: int = 0
	for i: int in 80:
		_tick()
		count = maxi(count, _fx.danger.count())
	assert_true(count > 0, "the warnings always show")


func test_the_heat_edge_comes_and_goes_in_steps() -> void:
	var edge: HeatEdge = HeatEdge.new()
	_nodes.append(edge)
	var levels: Dictionary[float, bool] = {}
	for i: int in 60:
		edge.update(true, 0.05)
		levels[edge.level] = true
	assert_almost_eq(edge.level, 1.0)
	assert_true(levels.size() <= 5, "%s" % [levels.keys()])
	for i: int in 60:
		edge.update(false, 0.05)
	assert_almost_eq(edge.level, 0.0)
