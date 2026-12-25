extends TestCase
## What the world events look like (SPEC 11.7, src/game/events/): the weather at each place and
## its fades, the red of a blood moon, notices, the kill streak, elites, strikes and doused
## fires; a world in the middle of something shows it at once, and no view changes the state.
## Nodes not in the tree, driven by hand.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const FEET: Vector2 = Vector2(200, 140)
const STEP: float = 0.1
const SCREEN: Vector2 = Vector2(480, 270)

var _state: GameState = null
var _player: PlayerState = null
var _nodes: Array[Node] = []
var _views: EventViews = null
var _fx: WeaponFx = null
var _tint: NightTint = null
var _world_view: WorldView = null


func before_each() -> void:
	_state = MapFixture.grass_state(40, 30)
	_player = MapFixture.add_player(_state, FEET)


func after_each() -> void:
	AccessOptions.reduce_flashing = false
	AccessOptions.big_messages = false
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	_views = null
	_fx = null


func _build() -> EventViews:
	_world_view = WorldViewScene.instantiate() as WorldView
	_world_view.build_world(_state.world)
	var controller: PlayerController = PlayerController.new()
	var view: PlayerView = PlayerView.new()
	view.controller = controller
	view.position = _player.position
	_world_view.entities_root.add_child(view)
	var combat: CombatViews = CombatViews.new()
	combat.setup(_world_view.entities_root, _world_view, view, null)
	var feedback: WorldFeedback = WorldFeedback.new()
	feedback.setup(_world_view, view, null, combat.numbers, null, null)
	_fx = WeaponFx.new()
	_fx.setup(feedback, combat, null, null)
	_tint = NightTint.new()
	_views = EventViews.new()
	_views.setup(_world_view, view, combat, null, _tint, _fx)
	_nodes.append_array([_views, _fx, feedback, combat, controller, _tint, _world_view])
	return _views


func _run(seconds: float = 0.0) -> void:
	for i: int in maxi(ceili(seconds / STEP), 1):
		var delta: float = STEP if seconds > 0.0 else 0.0
		_fx.combat.enemies.sync(_state)
		_fx.update(_state, delta)
		_views.update(_state, Transform2D.IDENTITY, SCREEN, delta)


func _send(type: StringName, data: Dictionary = {}, player_id: int = 0) -> void:
	var e: GameEvent = GameEvent.new(type, data, player_id)
	_views.event_hud.notices.on_event(e, 1)
	_views.elites.on_event(e, _state)
	_views.strikes.on_event(e)


func _enemy(id: StringName, at: Vector2, power: StringName = &"") -> EntityState:
	var enemy: EntityState = Enemies.spawn(_state, id, at)
	if not power.is_empty():
		Elites.make(_state, enemy, power)
	return enemy


func _start_moon(wave: int, age: int) -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(23, 0)
	_state.tick = 5000
	var events: WorldEvents = _state.world.events
	events.enabled = true
	events.moon_day = _state.clock.day
	events.moon_active = true
	events.wave = wave
	events.wave_tick = _state.tick + BloodMoon.WAVE_TICKS - age


# --- Weather ------------------------------------------------------------------------------

func test_weather_fades_in_and_out_in_two_seconds() -> void:
	var fade: WeatherFade = WeatherFade.new()
	fade.advance(Weather.CLEAR, 0.0)
	assert_true(fade.is_clear())
	fade.advance(Weather.RAIN, 1.0)
	assert_almost_eq(fade.weight(Weather.RAIN), 0.5, 0.01)
	assert_almost_eq(fade.weight(Weather.CLEAR), 0.5, 0.01)
	fade.advance(Weather.RAIN, 1.0)
	assert_almost_eq(fade.weight(Weather.RAIN), 1.0, 0.01)
	fade.advance(Weather.FOG, 2.0)
	assert_almost_eq(fade.weight(Weather.RAIN), 0.0, 0.01)
	assert_almost_eq(fade.weight(Weather.FOG), 1.0, 0.01)
	fade.advance(Weather.CLEAR, 2.0)
	assert_false(fade.is_clear(), "puddles stay for a while")
	fade.advance(Weather.CLEAR, WeatherFade.DRY_SECONDS)
	assert_true(fade.is_clear())


func test_a_loaded_storm_shows_at_once() -> void:
	_state.world.events.weather = Weather.STORM
	_build()
	_run()
	assert_almost_eq(_views.weather.fade.weight(Weather.STORM), 1.0)
	assert_true(_views.weather.sky.visible)
	assert_true(_views.weather.falls[FallLook.RAIN].visible)
	assert_true(_views.weather.splashes.visible)


func test_clear_weather_draws_nothing_and_makes_no_layers() -> void:
	_build()
	_run(0.5)
	assert_false(_views.weather.sky.visible)
	assert_false(_views.weather.splashes.visible)
	assert_false(_views.weather.puddles.visible)
	assert_eq(_views.weather.falls.size(), 0)


func test_each_land_has_its_own_weather() -> void:
	_state.world.events.weather = Weather.STORM
	var map: WorldMap = _state.world.map
	for y: int in range(0, 30):
		for x: int in range(20, 40):
			map.terrain[map.index_of(Vector2i(x, y))] = Terrain.SNOW if x < 30 else Terrain.ASH
	_build()
	_run()
	assert_eq(_views.weather.now, Weather.STORM)
	_views.player_view.position = WorldState.tile_center(Vector2i(25, 8))
	_state.tick += 1
	_run(2.1)
	assert_eq(_views.weather.now, Weather.SNOW)
	assert_true(_views.weather.falls[FallLook.SNOW].visible)
	assert_false(_views.weather.falls[FallLook.RAIN].visible, "the rain stopped")
	_views.player_view.position = WorldState.tile_center(Vector2i(35, 8))
	_state.tick += 1
	_run(2.1)
	assert_eq(_views.weather.now, Weather.ASH)
	assert_true(_views.weather.falls[FallLook.ASH].visible)


func test_the_weather_tint_is_weaker_at_night() -> void:
	var fade: WeatherFade = WeatherFade.new()
	assert_eq(fade.tint(0.0), Color.WHITE)
	fade.advance(Weather.STORM, 0.0)
	assert_true(fade.tint(0.0).get_luminance() < 0.75)
	assert_true(fade.tint(1.0).get_luminance() > fade.tint(0.0).get_luminance())


func test_a_storm_has_more_drops_than_rain() -> void:
	var rain: WeatherFade = WeatherFade.new()
	rain.advance(Weather.RAIN, 0.0)
	var storm: WeatherFade = WeatherFade.new()
	storm.advance(Weather.STORM, 0.0)
	assert_true(FallLook.density(FallLook.RAIN, storm) > FallLook.density(FallLook.RAIN, rain) * 2.0)
	assert_eq(FallLook.density(FallLook.SNOW, storm), 0.0)


func test_what_falls_stays_on_whole_screen_pixels() -> void:
	var sky: SkyCanvas = SkyCanvas.new()
	_nodes.append(sky)
	for zoom: float in [1.0, 1.5, 2.0]:
		var to_screen: Transform2D = Transform2D(0.0, Vector2.ONE * zoom, 0.0, Vector2(-37, -91))
		sky.fit(to_screen, SCREEN)
		var on_screen: Transform2D = to_screen * sky.transform
		assert_almost_eq(on_screen.origin, Vector2.ZERO, 0.01, "zoom %s" % zoom)
		assert_almost_eq(on_screen.get_scale().x, 2.0 if zoom >= 2.0 else 1.0, 0.001, "zoom %s" % zoom)
		assert_true((sky.area() * on_screen.get_scale().x).x >= SCREEN.x)


func test_it_stays_dry_in_the_room_and_only_there() -> void:
	var at: Vector2i = Vector2i(12, 8)
	for y: int in range(-2, 3):
		for x: int in range(-2, 3):
			if absi(x) == 2 or absi(y) == 2:
				_state.world.structures[at + Vector2i(x, y)] = WorldState.make_structure_entry(&"wall")
	var mask: ShelterMask = ShelterMask.new()
	mask.update(_state, at, 0.0)
	assert_true(mask.is_sheltered)
	assert_almost_eq(mask.inside, 1.0, 0.001, "at once after loading")
	assert_true(mask.tiles.has(at + Vector2i(1, 1)))
	assert_true(mask.tiles.has(at + Vector2i(2, 2)), "the walls too")
	assert_false(mask.tiles.has(at + Vector2i(3, 0)), "it rains outside")
	mask.update(_state, at + Vector2i(5, 0), 0.2)
	assert_false(mask.is_sheltered)
	assert_true(mask.inside > 0.0 and mask.inside < 1.0, "fades")


func test_a_roof_keeps_the_rain_off_its_tiles() -> void:
	var at: Vector2i = Vector2i(12, 8)
	for x: int in 3:
		_state.world.roofs[at + Vector2i(x, 0)] = &"thatch_roof"
	var covered: Dictionary[Vector2i, bool] = ShelterMask.covered_tiles(_state, at)
	assert_eq(covered.size(), 3)


func test_puddles_lie_on_free_ground_and_stay_in_place() -> void:
	var all: Array[Vector2i] = PuddlesView.places_in(_state, Rect2i(0, 0, 40, 30))
	assert_true(all.size() > 3)
	assert_eq(PuddlesView.places_in(_state, Rect2i(0, 0, 40, 30)), all)
	_state.world.structures[all[0]] = WorldState.make_structure_entry(&"chest")
	assert_false(PuddlesView.places_in(_state, Rect2i(0, 0, 40, 30)).has(all[0]))


# --- Blood moon ---------------------------------------------------------------------------

func test_the_dusk_before_turns_red_bit_by_bit() -> void:
	var events: WorldEvents = _state.world.events
	events.enabled = true
	events.moon_day = _state.clock.day
	_state.clock.tick_in_day = ClockState.ticks_at(19, 0)
	assert_eq(MoonLook.red_of(_state), 0.0)
	_state.clock.tick_in_day = ClockState.ticks_at(20, 30)
	var half: float = MoonLook.red_of(_state)
	assert_almost_eq(half, MoonLook.DUSK_RED * 0.5, 0.01)
	assert_eq(MoonLook.badge_text(_state), "Tonight")
	events.moon_day += 1
	assert_eq(MoonLook.red_of(_state), 0.0, "tomorrow's is not red today")
	assert_eq(MoonLook.badge_text(_state), "")


func test_a_blood_moon_joined_in_the_middle_is_red_at_once_and_fades_later() -> void:
	_start_moon(3, 300)
	_build()
	_run()
	assert_almost_eq(_views.moon.red, 1.0)
	assert_eq(_views.event_hud.badge.text, "Wave 3")
	assert_false(_views.event_hud.arrow.visible, "that wave came long ago")
	assert_null(_views.event_hud.notices.current)
	_state.world.events.moon_active = false
	_state.world.events.moon_day += 10
	_run(MoonLook.FADE_SECONDS * 0.5)
	assert_true(_views.moon.red > 0.3 and _views.moon.red < 0.7)
	_run(MoonLook.FADE_SECONDS)
	assert_eq(_views.moon.red, 0.0)
	assert_false(_views.event_hud.badge.visible)


func test_the_red_night_stays_bright_enough() -> void:
	var look: MoonLook = MoonLook.new()
	look.red = 1.0
	var night: Color = look.grade(NightTint.NIGHT, 1.0)
	assert_true(night.r > night.b and night.r > night.g, "red")
	assert_true(night.get_luminance() >= NightTint.NIGHT.get_luminance(), "not darker than a plain night")
	var storm: WeatherFade = WeatherFade.new()
	storm.advance(Weather.STORM, 0.0)
	assert_true(look.calm(storm.tint(1.0)).get_luminance() > storm.tint(1.0).get_luminance())


func test_the_arrow_points_at_a_new_wave_for_three_seconds() -> void:
	_start_moon(2, 10)
	_state.world.events.wave_angle = 0.0
	_build()
	_run()
	assert_true(_views.event_hud.arrow.visible, "also when joining in this moment")
	assert_true(_views.event_hud.arrow.at.x > SCREEN.x * 0.8, "at the right edge")
	_state.tick += MoonLook.ARROW_TICKS
	_run()
	assert_false(_views.event_hud.arrow.visible)
	_state.world.events.wave = 0
	assert_eq(MoonLook.arrow_age(_state), -1.0, "no wave yet")


func test_directions_have_names() -> void:
	assert_eq(MoonLook.direction_name(Vector2.UP), "north")
	assert_eq(MoonLook.direction_name(Vector2(-1, 1)), "south-west")
	assert_eq(MoonLook.direction_name(Vector2.RIGHT), "east")


func test_the_chest_of_the_moon_glints_until_it_is_empty() -> void:
	var tile: Vector2i = Vector2i(12, 8)
	_state.world.structures[tile] = WorldState.make_structure_entry(&"moon_chest")
	var def: StructureDef = ContentDB.structure(&"moon_chest")
	assert_eq(StructureFrames.open_frame(&"moon_chest"), 2)
	assert_eq(StructureFrames.open_frame(&"chest"), 1)
	assert_eq(StructureFrames.frame_of(_state.world, tile, def, 0, 0), 0, "nothing in it")
	var inside: Inventory = Inventory.new(def.container_slots)
	_state.world.structures[tile][WorldState.KEY_INVENTORY] = inside
	inside.add(&"wood", 1)
	assert_true(StructureFrames.is_live(_state.world, tile, def))
	assert_eq(StructureFrames.frame_of(_state.world, tile, def, 0, 0), 1)
	assert_eq(StructureFrames.frame_of(_state.world, tile, def, 0, StructureFrames.GLINT_STEPS), 0)


# --- Notices ------------------------------------------------------------------------------

func test_notices_come_one_after_the_other() -> void:
	var notices: EventNotices = EventNotices.new()
	notices.on_event(GameEvent.new(&"meteor_shower_coming", {"count": 3}), 1)
	notices.on_event(GameEvent.new(&"blood_moon_started", {"night": 6}), 1)
	assert_eq(notices.current.topic, EventNotices.TOPIC_METEORS)
	notices.advance(EventNotices.LONG_SECONDS)
	assert_eq(notices.current.topic, EventNotices.TOPIC_MOON)
	notices.on_event(GameEvent.new(&"blood_moon_wave", {"wave": 2, "direction": Vector2.LEFT}), 1)
	assert_eq(notices.current.title, "Wave 2", "takes the place of the older one")
	assert_eq(notices.current.text, "From the west!")
	notices.advance(EventNotices.LONG_SECONDS)
	assert_null(notices.current)
	assert_eq(notices.alpha(), 0.0)


func test_only_the_own_survival_has_a_notice() -> void:
	assert_null(EventNotices.notice_of(GameEvent.new(&"blood_moon_survived", {"night": 6}, 2), 1))
	assert_not_null(EventNotices.notice_of(GameEvent.new(&"blood_moon_survived", {"night": 6}, 1), 1))
	assert_null(EventNotices.notice_of(GameEvent.new(&"weather_changed", {}), 1))


func test_the_notice_that_the_dragon_is_back() -> void:
	var notice: EventNotices.Notice = EventNotices.notice_of(GameEvent.new(&"boss_returned", {"def_id": &"dragon"}), 1)
	assert_eq(notice.title, "The dragon is back")
	var panel: NoticePanel = NoticePanel.new()
	assert_true(panel.show_notice(notice, 1.0))
	assert_eq(panel.icon.texture, UiAssets.map_marker(&"dragon_nest"))
	assert_eq(panel.icon.custom_minimum_size, panel.icon.texture.get_size() * 2.0)
	panel.free()


func test_a_notice_keeps_clear_of_the_moon_beside_the_clock() -> void:
	var place: Vector2 = EventHud.notice_place(Vector2i(188, 27), Vector2i(480, 270), 4, 318)
	assert_true(place.x + 188.0 < 318.0)
	assert_eq(EventHud.notice_place(Vector2i(100, 27), Vector2i(480, 270), 4, 480), Vector2(190, 4))


# --- Kill streak --------------------------------------------------------------------------

func test_a_streak_shows_from_the_second_kill_until_its_time_is_over() -> void:
	_player.kill_streak = 1
	_player.kill_streak_until = 100
	assert_eq(StreakView.shown_kills(_player, 10), 0)
	_player.kill_streak = 7
	assert_eq(StreakView.shown_kills(_player, 10), 7)
	assert_eq(StreakView.shown_kills(_player, 100), 0)
	assert_almost_eq(StreakView.time_left(_player, 100 - KillStreak.WINDOW_TICKS / 2, 0.0), 0.5, 0.01)


func test_a_streak_loaded_in_the_middle_shows_without_a_pop() -> void:
	_player.kill_streak = 7
	_player.kill_streak_until = _state.tick + 60
	_build()
	_run()
	var streak: StreakView = _views.event_hud.streak
	assert_true(streak.visible)
	assert_eq(streak.multiplier, 3)
	assert_almost_eq(streak.left, 0.5, 0.02)
	assert_false(streak.is_popping())
	_player.kill_streak = 10
	_run()
	assert_true(streak.is_popping(), "a new kill")
	assert_true(streak.is_flashing(), "and a higher multiplier")
	AccessOptions.reduce_flashing = true
	assert_false(streak.is_flashing())


func test_the_streak_covers_nothing_of_the_hud_and_not_the_middle() -> void:
	var screen: Vector2i = Vector2i(480, 270)
	var size: Vector2i = Vector2i(StreakView.SIZE)
	var stats: Array[Rect2i] = [Rect2i(4, 4, 80, 40)]
	var middle: Rect2i = Rect2i(140, 60, 200, 150)
	assert_false(Rect2i(EventHud.streak_place(screen, stats), size).intersects(middle))
	var left: Array[Rect2i] = [Rect2i(0, 60, 90, 170)]
	var place: Rect2i = Rect2i(EventHud.streak_place(screen, left), size)
	assert_false(place.intersects(left[0]))
	assert_false(place.intersects(middle))


# --- Elites -------------------------------------------------------------------------------

func test_every_power_has_a_look() -> void:
	for power: StringName in Elites.IDS:
		assert_true(EliteLooks.has(power), power)
		for width: float in [12.0, 30.0]:
			assert_not_null(FxSheet.of(EliteLooks.ring(power, width)), "%s %d" % [power, width])
	assert_false(EliteLooks.has(&""))


func test_a_giant_is_drawn_bigger_in_whole_pixels() -> void:
	var plain: EntityState = _enemy(&"wolf", FEET + Vector2(60, 0))
	var giant: EntityState = _enemy(&"wolf", FEET + Vector2(-60, 0), Elites.GIANT)
	_build()
	_run()
	var small: AnimatedCharacter = _fx.combat.enemies.view_of(plain.id).visual
	var big: AnimatedCharacter = _fx.combat.enemies.view_of(giant.id).visual
	assert_almost_eq(big.body_scale(), Elites.GIANT_SIZE, 0.05)
	assert_almost_eq(float(big.art_height()), float(small.art_height()) * big.body_scale(), 1.0)
	for cell: float in [16.0, 24.0, 32.0]:
		assert_eq(cell * EliteLooks.GIANT_DRAWN, roundf(cell * EliteLooks.GIANT_DRAWN))
	assert_eq(_fx.combat.enemies.view_of(giant.id).max_hp, Enemies.max_hp(giant))
	assert_null(_views.elites.look_of(plain.id))
	assert_eq(_views.elites.look_of(giant.id).tag.text, Elites.title(giant))


func test_names_of_elites_keep_apart_on_the_screen() -> void:
	var left: EntityState = _enemy(&"slime", FEET + Vector2(40, 0), Elites.BURNING)
	var right: EntityState = _enemy(&"slime", FEET + Vector2(50, 0), Elites.EXPLOSIVE)
	var far: EntityState = _enemy(&"slime", FEET + Vector2(900, 0), Elites.GOLDEN)
	_build()
	_run()
	for zoom: float in [1.0, 1.5, 2.0]:
		var screen: Vector2 = Vector2(480, 270)
		var to_screen: Transform2D = Transform2D(0.0, Vector2(zoom, zoom), 0.0, screen / 2.0 - FEET * zoom)
		_views.elites.place_names(FEET, to_screen, screen, [] as Array[Rect2i], 1.0)
		var rects: Array[Rect2] = []
		for enemy: EntityState in [left, right]:
			var look: EliteLook = _views.elites.look_of(enemy.id)
			assert_true(look.tag.visible)
			rects.append(to_screen * Rect2(look.view.position + look.tag.position + look.tag.box.position, look.tag.box.size))
		assert_false(rects[0].grow(-0.1).intersects(rects[1]), "zoom %s: %s" % [zoom, rects])
		assert_false(_views.elites.look_of(far.id).tag.visible, "off the screen: no name")


func test_an_elite_look_goes_with_its_enemy() -> void:
	var elite: EntityState = _enemy(&"slime", FEET + Vector2(40, 0), Elites.SWIFT)
	_build()
	_run()
	assert_not_null(_views.elites.look_of(elite.id))
	_state.entities.erase(elite.id)
	_state.tick += 1
	_run(0.2)
	assert_null(_views.elites.look_of(elite.id))


func test_enemies_go_up_in_smoke_and_a_golden_one_in_a_puff() -> void:
	var wolf: EntityState = _enemy(&"wolf", FEET + Vector2(60, 0))
	var gold: EntityState = _enemy(&"slime", FEET + Vector2(-60, 0), Elites.GOLDEN)
	_build()
	_run()
	_send(&"enemy_despawned", {"entity_id": wolf.id, "reason": BloodMoon.DESPAWN_SMOKE})
	assert_eq(_views.elites.ghosts.ghosts.size(), 1)
	_send(&"enemy_despawned", {"entity_id": gold.id, "reason": Elites.DESPAWN_ESCAPED})
	assert_eq(_views.elites.ghosts.ghosts.size(), 2)
	assert_true(_views.elites.glitter.alive >= 10)
	_send(&"enemy_despawned", {"entity_id": 999, "reason": BloodMoon.DESPAWN_SMOKE})


# --- Lightning and meteors ----------------------------------------------------------------

func test_lightning_never_strobes() -> void:
	var flash: SkyFlash = SkyFlash.new()
	assert_true(flash.start(1.0))
	assert_almost_eq(flash.level, 1.0)
	var bright: int = 1
	for i: int in 40:
		flash.advance(0.05)
		if flash.start(1.0):
			bright += 1
	assert_true(bright <= 3, "%d flashes in 2 s" % bright)
	flash.advance(2.0)
	AccessOptions.reduce_flashing = true
	flash.start(1.0)
	assert_true(flash.level <= 0.25)


func test_a_marked_meteor_shows_its_shadow_and_falls_after_loading() -> void:
	_state.world.events.strikes.append(WorldEvents.make_strike(Strikes.METEOR, FEET + Vector2(40, 0), 36.0, _state.tick + 20, 1, 0))
	_build()
	_run()
	assert_eq(_views.strikes.shadows.count(), 1)
	assert_eq(_fx.meteors.count(), 0, "still high up")
	_state.tick += 16
	_run()
	assert_eq(_fx.meteors.count(), 1)
	_state.world.events.strikes.clear()
	_run()
	assert_eq(_views.strikes.shadows.count(), 0)
	assert_eq(_fx.meteors.count(), 0)


func test_shadows_grow_until_the_hit() -> void:
	assert_eq(StrikeShadows.shadow_of(FEET, 36.0, 2.0).z, 0.0)
	assert_true(StrikeShadows.shadow_of(FEET, 36.0, 0.5).z < StrikeShadows.shadow_of(FEET, 36.0, 0.0).z)
	assert_eq(StrikeShadows.shadow_of(FEET, 36.0, 0.0).z, 18.0)


func test_strikes_leave_marks() -> void:
	_build()
	_run()
	_send(&"strike_landed", {"kind": Strikes.LIGHTNING, "position": FEET, "radius": 24.0})
	assert_almost_eq(_views.strikes.flash.level, 1.0)
	assert_true(_fx.glow.active_count() >= 2)
	assert_true(_fx.ground.active_count() >= 3)
	_fx.resync()
	_send(&"strike_landed", {"kind": Strikes.METEOR, "position": FEET, "radius": 36.0})
	assert_eq(_fx.ground.active_count(), 2, "a hot and a cold crater")
	_send(&"tree_split", {"tile": Vector2i(12, 8), "node_id": &"tree"})


func test_a_meteor_rock_glows_until_it_is_mined() -> void:
	var tile: Vector2i = Vector2i(16, 8)
	_build()
	_run(0.6)
	assert_null(_world_view.node_sprite(tile))
	for e: GameEvent in Meteors.leave_rock(_state, tile):
		_send(e.type, e.data)
	_world_view.refresh_node(tile)
	_run()
	var sprite: Sprite2D = _world_view.node_sprite(tile)
	if not assert_not_null(sprite, "drawn although no node was there before"):
		return
	assert_eq(sprite.texture, StrikesFx.ROCK_GLOW)
	assert_eq(sprite.hframes, StrikesFx.ROCK_FRAMES)
	_state.world.planted.erase(tile)
	_world_view.refresh_node(tile)
	_run(0.6)
	assert_eq(_views.strikes.rocks.size(), 0)


# --- Campfires, fields --------------------------------------------------------------------

func test_a_doused_campfire_smokes_without_flame_or_light() -> void:
	var tile: Vector2i = Vector2i(12, 8)
	_state.world.structures[tile] = WorldState.make_structure_entry(&"campfire")
	var def: StructureDef = ContentDB.structure(&"campfire")
	var lights: LightLayer = LightLayer.new()
	_nodes.append(lights)
	lights.build(_state.world)
	assert_eq(lights.light_count(), 1)
	assert_true(StructureFrames.is_live(_state.world, tile, def))
	assert_ne(StructureFrames.frame_of(_state.world, tile, def, 0, 1), 0)
	_state.world.structures[tile][WorldState.KEY_OUT] = 1
	lights.refresh_tile(_state.world, tile)
	assert_eq(lights.light_count(), 0)
	assert_false(StructureFrames.is_live(_state.world, tile, def))
	assert_eq(StructureFrames.frame_of(_state.world, tile, def, 0, 1), 0)
	_build()
	_run(0.5)
	assert_true(_views.smoke.alive > 0)
	assert_eq(_fx.feedback.campfire_count(), 0, "no embers")
	_state.world.structures[tile].erase(WorldState.KEY_OUT)
	lights.refresh_tile(_state.world, tile)
	assert_eq(lights.light_count(), 1)


func test_events_redraw_fires_and_wet_fields() -> void:
	var tile: Vector2i = Vector2i(12, 8)
	for type: StringName in [&"campfire_out", &"campfire_lit"]:
		assert_eq(WorldChanges.redraw_for(_state.world, GameEvent.new(type, {"tile": tile})).structures, [tile] as Array[Vector2i])
	var tiles: Array[Vector2i] = [Vector2i(3, 3), Vector2i(4, 3)]
	assert_eq(WorldChanges.redraw_for(_state.world, GameEvent.new(&"rain_watered", {"tiles": tiles})).ground, tiles)


func test_shooting_stars_only_while_meteors_are_to_come() -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(23, 0)
	_build()
	_run(3.0)
	assert_false(_views.stars.visible)
	_state.world.events.meteors_left = 2
	_run(3.0)
	assert_true(_views.stars.visible)
	assert_true(_views.stars.stars.size() <= ShootingStars.MAX)


# --- The rule of every view ---------------------------------------------------------------

func test_the_views_never_change_the_state() -> void:
	_start_moon(2, 5)
	_state.world.events.weather = Weather.STORM
	_state.world.events.strikes.append(WorldEvents.make_strike(Strikes.METEOR, FEET, 36.0, _state.tick + 5, 1, 0))
	_state.world.structures[Vector2i(14, 8)] = WorldState.make_structure_entry(&"campfire")
	_state.world.structures[Vector2i(14, 8)][WorldState.KEY_OUT] = 1
	_state.world.roofs[Vector2i(12, 8)] = &"thatch_roof"
	_player.kill_streak = 7
	_player.kill_streak_until = _state.tick + 60
	var enemy: EntityState = _enemy(&"wolf", FEET + Vector2(50, 10), Elites.GOLDEN)
	_build()
	var before: String = StateHash.of_state(_state)
	_run(1.0)
	_send(&"strike_landed", {"kind": Strikes.LIGHTNING, "position": FEET, "radius": 24.0})
	_send(&"blood_moon_wave", {"wave": 2, "count": 3, "direction": Vector2.UP})
	_send(&"enemy_healed", {"entity_id": enemy.id, "amount": 3, "hp_left": 5})
	_run(1.0)
	_views.resync()
	_run(0.3)
	assert_eq(StateHash.of_state(_state), before)
