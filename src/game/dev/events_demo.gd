extends Node
## Dev scene for the world events (SPEC 11.7) in the real game: every case of SHOTS on a real
## world. Run it to look at one `shot` (playable; the environment variable EVENTS_SHOT picks
## another one), or capture it windowed:
##   EVENTS_SHOT=fog tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/events_demo.tscn --out=fog.png --delay=1.5
## With EVENTS_DIR=<folder> it saves the pictures of every shot (or of those in EVENTS_SHOT,
## split by commas) there as events_<shot>.png and _3x.png, then quits. EVENTS_BENCH=1 measures
## frames of a storm in a blood moon with 20 enemies, prints them and quits. EVENTS_CALM=1 looks
## at them with less flashing.
##
## It starts unsaved worlds with WORLD_SEED and writes GameServer.state before it instances
## main.tscn (dev only: views never do this). The systems of STILL are off, so what is staged
## stays. Hints and settings of the player are not touched (HintStore.path).

const MAIN_SCENE: PackedScene = preload("res://main.tscn")
const WORLD_SEED: int = 42
const SETTLE_SECONDS: float = 1.4
const UPSCALE: int = 3
## Shots that have to wait for something.
const LATER: Dictionary[StringName, float] = {&"meteors": 4.0, &"fires": 3.0, &"bolt": 1.5, &"meteor_rock": 6.0}
const STILL: Array[StringName] = [&"EnemyAISystem", &"RaidSystem", &"SpawnSystem", &"WeatherSystem", &"BloodMoon",
		&"Meteors", &"AnimalSystem", &"SurvivalSystem"]
const SHOTS: Array[StringName] = [&"clear", &"rain", &"rain_zoom15", &"rain_zoom2", &"rain_night", &"rain_inside", &"storm",
		&"fog", &"fog_zoom2", &"snow", &"ash", &"moon_dusk", &"moon_start", &"moon_wave", &"moon_waves", &"moon_over", &"meteors",
		&"bolt", &"bolt_tree", &"meteor", &"meteor_rock", &"blast",
		&"elites", &"elites_big", &"elites_night", &"elites_move", &"streak3", &"streak5", &"streak_big", &"notice_big", &"dragon_back", &"fires", &"busy"]
const AREA: Rect2i = Rect2i(-13, -8, 27, 16)
const BENCH_ENEMIES: int = 20
const BENCH_SECONDS: float = 5.0

@export var shot: StringName = &"rain"

var _main: Node = null
var _state: GameState = null
var _player: PlayerState = null
var _at: Vector2i = Vector2i.ZERO


func _ready() -> void:
	GameServer.make_friend_codes = false
	HintStore.path = "user://_events_demo_hints.cfg"
	AccessOptions.reduce_flashing = not OS.get_environment("EVENTS_CALM").is_empty()
	var wanted: String = OS.get_environment("EVENTS_SHOT")
	if not OS.get_environment("EVENTS_BENCH").is_empty():
		_bench.call_deferred()
	elif not OS.get_environment("EVENTS_DIR").is_empty():
		_save_all.call_deferred(OS.get_environment("EVENTS_DIR"), wanted)
	else:
		if not wanted.is_empty():
			shot = StringName(wanted)
		_show(shot)


func _save_all(folder: String, wanted: String) -> void:
	var shots: Array[StringName] = SHOTS
	if not wanted.is_empty():
		shots = []
		for part: String in wanted.split(","):
			shots.append(StringName(part))
	for id: StringName in shots:
		_show(id)
		await get_tree().create_timer(LATER.get(id, SETTLE_SECONDS)).timeout
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		var stem: String = "%s/events_%s" % [folder, id]
		image.save_png(stem + ".png")
		image.resize(image.get_width() * UPSCALE, image.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
		image.save_png(stem + "_3x.png")
		print("Saved ", stem, ", stars: ", (_main.get("event_views") as EventViews).stars.stars.size())
	get_tree().quit(0)


## A new world with `id` staged in it.
func _show(id: StringName) -> void:
	_new_world()
	var events: WorldEvents = _state.world.events
	match id:
		&"rain", &"rain_zoom15", &"rain_zoom2", &"storm", &"fog", &"fog_zoom2":
			_place_open(_player.position)
			events.weather = StringName(String(id).get_slice("_", 0))
			_enemies([&"wolf", &"slime", &"goblin", &"skeleton"], [&""])
		&"rain_night":
			_place_open(_player.position)
			_set_time(23, 0)
			events.weather = Weather.RAIN
			_structure(Vector2i(-4, 1), &"torch")
			_structure(Vector2i(4, -2), &"lantern")
			_enemies([&"wolf", &"slime"], [&""])
		&"rain_inside":
			_place_open(_player.position)
			events.weather = Weather.STORM
			_house()
		&"snow":
			_place_open(_find_land([Terrain.SNOW]))
			events.weather = Weather.STORM
			_enemies([&"frost_wolf", &"ice_slime"], [&""])
		&"ash":
			_place_open(_find_land([Terrain.ASH, Terrain.BASALT]))
			events.weather = Weather.STORM
			_enemies([&"ember_imp", &"fire_slime"], [&""])
		&"moon_dusk":
			_place_open(_player.position)
			_set_time(20, 40)
			events.moon_day = _state.clock.day
			_structure(Vector2i(3, 1), &"campfire")
		&"moon_start", &"moon_wave", &"moon_waves":
			_place_open(_player.position)
			_moon(0 if id == &"moon_start" else 3, 2.4 if id == &"moon_wave" else -0.35)
			_structure(Vector2i(-3, 1), &"campfire")
			_structure(Vector2i(5, 2), &"torch")
			_enemies([&"wolf", &"goblin", &"skeleton", &"slime", &"wolf", &"skeleton"], [&"", &"", &"", &"", &"swift", &""])
		&"moon_over":
			_place_open(_player.position)
			_set_time(5, 20)
			_structure(Vector2i(2, 1), &"moon_chest")
			_enemies([&"wolf", &"goblin", &"skeleton"], [&""])
		&"meteors":
			_place_open(_player.position)
			_set_time(22, 0)
			events.meteors_left = 4
			events.meteor_tick = 1 << 30
		&"bolt", &"bolt_tree":
			_place_open(_player.position)
			_state.clock.tick_in_day = ClockState.ticks_at(12 if id == &"bolt" else 23)
			events.weather = Weather.STORM
			_enemies([&"wolf", &"goblin"], [&""])
		&"meteor", &"meteor_rock":
			_place_open(_player.position)
			_set_time(23, 0)
			_enemies([&"wolf", &"goblin"], [&""])
		&"blast":
			_place_open(_player.position)
			_enemy(&"wolf", Vector2i(3, 0), Elites.EXPLOSIVE)
		&"elites", &"elites_night":
			_place_open(_player.position)
			_set_time(12 if id == &"elites" else 23, 0)
			_line([&"wolf", &"goblin"])
		&"elites_big":
			_place_open(_player.position)
			_line([&"slime", &"yeti"])
		&"elites_move":
			_place_open(_player.position)
			_enemy(&"wolf", Vector2i(-6, 2), Elites.SWIFT)
			_enemy(&"goblin", Vector2i(3, 0), Elites.VAMPIRE)
			_enemy(&"slime", Vector2i(0, 3), Elites.GOLDEN)
		&"streak3", &"streak5", &"streak_big":
			_place_open(_player.position)
			_player.kill_streak = 5 if id == &"streak3" else 16
			_enemies([&"wolf", &"slime", &"goblin"], [&""])
			_player.kill_streak_until = _state.tick + KillStreak.WINDOW_TICKS
		&"fires":
			_place_open(_player.position)
			_set_time(21, 30)
			for x: int in [-3, 3]:
				_structure(Vector2i(x, 0), &"campfire")
			_state.world.structures[_at + Vector2i(-3, 0)][WorldState.KEY_OUT] = 1
		&"busy":
			_stage_bench()
		_:
			_place_open(_player.position)
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var camera: Camera2D = _main.get("camera") as Camera2D
	if String(id).ends_with("zoom15"):
		camera.zoom = Vector2.ONE * 1.5
	elif String(id).ends_with("zoom2"):
		camera.zoom = Vector2.ONE * 2.0
	AccessOptions.big_messages = String(id).ends_with("_big") and id != &"elites_big"
	_send_later(id)


## Something of `kind` lands at `offset` (px from the player) in `ticks`.
func _strike(kind: StringName, offset: Vector2, radius: float, ticks: int) -> void:
	GameServer.event.emit(Strikes.mark(_state, kind, _player.position + offset, radius, ticks, 1))


## The tree nearest to the player.
func _tree() -> Vector2i:
	var best: Vector2i = _at
	for y: int in range(-7, 7):
		for x: int in range(-13, 13):
			var tile: Vector2i = _at + Vector2i(x, y)
			if Strikes.is_tree(_state.world.live_node_at(tile)) and (best == _at or tile.distance_to(_at) < best.distance_to(_at)):
				best = tile
	return best


## What comes with an event.
func _send_later(id: StringName) -> void:
	await get_tree().create_timer(0.4).timeout
	match id:
		&"bolt":
			_strike(Strikes.LIGHTNING, Vector2(70, 20), Strikes.LIGHTNING_RADIUS_PX, Strikes.LIGHTNING_TICKS)
		&"bolt_tree":
			_strike(Strikes.LIGHTNING, WorldState.tile_center(_tree()) - _player.position, Strikes.LIGHTNING_RADIUS_PX,
					Strikes.LIGHTNING_TICKS)
		&"meteor", &"meteor_rock":
			_strike(Strikes.METEOR, WorldState.tile_center(_at + Vector2i(-2, 3)) - _player.position,
					Meteors.RADIUS_PX, Meteors.WARN_TICKS)
		&"blast":
			for enemy: EntityState in _state.entities.values().filter(_is_enemy):
				_strike(Strikes.BLAST, enemy.position - _player.position, 40.0, 20)
		&"moon_dusk", &"notice_big":
			_send(&"blood_moon_coming", {"night": _state.clock.day})
		&"dragon_back":
			_send(&"boss_returned", {"def_id": &"dragon"})
		&"moon_start":
			_send(&"blood_moon_started", {"night": _state.clock.day})
		&"moon_wave", &"moon_waves":
			_send(&"blood_moon_wave", {"wave": 3, "count": 6, "direction": Vector2.from_angle(_state.world.events.wave_angle)})
		&"moon_over":
			_send(&"blood_moon_survived", {"night": 1, "tile": _at + Vector2i(2, 1)}, _player.id)
			await get_tree().create_timer(0.55).timeout
			for enemy: EntityState in _state.entities.values().filter(_is_enemy):
				GameServer.event.emit(Enemies.despawn(_state, enemy, BloodMoon.DESPAWN_SMOKE))
		&"elites_move":
			var wolf: EntityState = null
			for enemy: EntityState in _state.entities.values().filter(_is_enemy):
				match Elites.power_of(enemy):
					Elites.SWIFT:
						wolf = enemy
					Elites.VAMPIRE:
						_send(&"enemy_healed", {"entity_id": enemy.id, "amount": 6, "hp_left": enemy.hp})
					Elites.GOLDEN:
						GameServer.event.emit(Enemies.despawn(_state, enemy, Elites.DESPAWN_ESCAPED))
			for i: int in 60:
				wolf.position.x += 4.0
				await GameServer.pre_step
		&"meteors":
			_send(&"meteor_shower_coming", {})
		&"streak5", &"streak3":
			await get_tree().create_timer(0.85).timeout
			_player.kill_streak += 1


func _is_enemy(entity: EntityState) -> bool:
	return entity.kind == EntityState.KIND_ENEMY


func _send(type: StringName, data: Dictionary, player_id: int = 0) -> void:
	GameServer.event.emit(GameEvent.new(type, data, player_id))


func _new_world() -> void:
	if _main != null:
		remove_child(_main)
		_main.free()
		_main = null
	GameServer.new_game("", WORLD_SEED)
	_state = GameServer.state
	_player = _state.players[1]
	_player.hunger = 80.0
	_set_time(12, 0)
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if STILL.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)


func _set_time(hour: int, minute: int) -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(hour, minute)


## Puts the player near `near`, with AREA around him free.
func _place_open(near: Vector2) -> void:
	_at = WorldMap.world_to_tile(near)
	var room: Vector2i = DevPaths.make_open_area(_state, _at, Vector2i(-7, -4), Vector2i(15, 8))
	if room.x >= 0:
		_at = room
	_player.position = DevPaths.stand_position(_at)
	_player.facing = Vector2i.DOWN


## Middle of a piece of land of `kinds`, the nearest to the start.
func _find_land(kinds: Array[int]) -> Vector2:
	var map: WorldMap = _state.world.map
	var start: Vector2i = map.spawn_tile if Terrain.SNOW in kinds else WorldMap.entrance_tile(map.lairs[WorldGen.LAIR_DRAGON_NEST])
	var best: Vector2i = start
	var best_distance: int = 1 << 30
	for y: int in range(12, map.height - 12, 2):
		for x: int in range(16, map.width - 16, 2):
			var tile: Vector2i = Vector2i(x, y)
			var distance: int = (tile - start).length_squared()
			if distance >= best_distance:
				continue
			var fits: bool = true
			for offset: Vector2i in [Vector2i.ZERO, Vector2i(6, 0), Vector2i(-6, 0), Vector2i(0, 4), Vector2i(0, -4)]:
				fits = fits and map.terrain_at(tile + offset) in kinds
			if fits:
				best = tile
				best_distance = distance
	return DevPaths.stand_position(best)


func _structure(offset: Vector2i, id: StringName) -> void:
	_state.world.structures[_at + offset] = WorldState.make_structure_entry(id)


func _enemies(ids: Array[StringName], powers: Array[StringName]) -> void:
	const SPOTS: Array[Vector2i] = [Vector2i(3, 0), Vector2i(-3, 2), Vector2i(6, -3), Vector2i(-6, -2), Vector2i(1, 4),
			Vector2i(-2, -4), Vector2i(7, 3), Vector2i(-7, 3)]
	for i: int in ids.size():
		_enemy(ids[i], SPOTS[i % SPOTS.size()], powers[i % powers.size()])


func _enemy(id: StringName, offset: Vector2i, power: StringName) -> void:
	var enemy: EntityState = Enemies.spawn(_state, id, DevPaths.stand_position(_at + offset))
	if enemy != null and not power.is_empty():
		Elites.make(_state, enemy, power)
		if power == Elites.VAMPIRE:
			@warning_ignore("integer_division")
			enemy.hp = enemy.hp / 2
	if enemy != null:
		enemy.facing = Vector2i.LEFT if offset.x > 0 else Vector2i.RIGHT


## Every power side by side, a row for each kind of `ids`, in a zigzag: the names are wide.
func _line(ids: Array[StringName]) -> void:
	for row: int in ids.size():
		_enemy(ids[row], Vector2i(-12, row * 6 - 4), &"")
		for i: int in Elites.IDS.size():
			_enemy(ids[row], Vector2i(i * 3 - 9, row * 6 - 4 + (i % 2) * 2), Elites.IDS[i])


func _moon(wave: int, angle: float) -> void:
	_set_time(23, 0)
	var events: WorldEvents = _state.world.events
	events.moon_day = _state.clock.day
	events.moon_active = true
	events.wave = wave
	events.wave_angle = angle
	events.wave_tick = _state.tick + BloodMoon.WAVE_TICKS


## A small house around the player, a roof over it, one wall and a tree outside.
func _house() -> void:
	for y: int in range(-3, 3):
		for x: int in range(-3, 4):
			var tile: Vector2i = _at + Vector2i(x, y)
			if x == -3 or x == 3 or y == -3 or y == 2:
				_state.world.structures[tile] = WorldState.make_structure_entry(&"door" if y == 2 and x == 0 else &"wall")
			else:
				_state.world.floors[tile] = &"floor"
			_state.world.roofs[tile] = &"thatch_roof"
	_structure(Vector2i(-2, -2), &"bed")
	_structure(Vector2i(2, -2), &"campfire")


func _stage_bench() -> void:
	_place_open(_player.position)
	_moon(4, 0.8)
	_state.world.events.weather = Weather.STORM
	var ids: Array[StringName] = [&"wolf", &"skeleton", &"slime", &"goblin"]
	for i: int in BENCH_ENEMIES:
		@warning_ignore("integer_division")
		_enemy(ids[i % 4], Vector2i(i % 5 * 3 - 6, i / 5 * 3 - 5), Elites.IDS[i % 7] if i % 3 == 0 else &"")
	_player.kill_streak = 7
	_player.kill_streak_until = _state.tick + 100000


func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for id: StringName in [&"clear", &"storm", &"fog", &"busy"]:
		_show(id)
		await get_tree().create_timer(2.0).timeout
		var views: EventViews = _main.get("event_views") as EventViews
		var on: Array[float] = await _measure()
		var cost: float = _cpu_cost(views)
		views.process_mode = Node.PROCESS_MODE_DISABLED
		views.weather.sky.visible = false
		views.weather.splashes.visible = false
		views.weather.puddles.visible = false
		views.event_hud.visible = false
		var off: Array[float] = await _measure()
		print("events_bench %s: frame %.2f ms with the event views (%d draw calls), %.2f ms without (%d); update() %.3f ms"
				% [id, on[0], int(on[1]), off[0], int(off[1]), cost])
	get_tree().quit(0)


## [milliseconds per frame, draw calls].
func _measure() -> Array[float]:
	var frames: int = 0
	var start: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < int(BENCH_SECONDS * 1000000.0):
		await get_tree().process_frame
		frames += 1
	var calls: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	return [float(Time.get_ticks_usec() - start) / 1000.0 / float(frames), calls]


## Milliseconds of one EventViews.update() on this computer's processor.
func _cpu_cost(views: EventViews) -> float:
	var start: int = Time.get_ticks_usec()
	for i: int in 300:
		views.update(_state, get_viewport().get_canvas_transform(), Vector2(480, 270), 0.016)
	return float(Time.get_ticks_usec() - start) / 300000.0
