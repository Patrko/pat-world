extends Node
## Dev scene for the Ember Wastes (SPEC 11.6): the real game scene in an unsaved world,
## temporary settings and token, no friend codes, nothing on the network.
##
## - Played normally: the player stands at the border of the wastes with good gear.
## - `-- --out=<folder>`: pictures of the land, every enemy with its attacks and death, the
##   status effects on small and big bodies, the circles of strikes and the dragon things, by
##   day and night; named
##   <stage>_<day|night>_<n>.png, then quits. Run it windowed with --fixed-fps 60;
##   --stages=land,fire_slime and --time=night pick some.
## - `-- --border`: sprints across the border and back without vsync, prints the frame times.
## The dragon itself: dragon_demo. Dev only: views never write state like this.

const MAIN_SCENE: String = "res://main.tscn"
const FOLDER: String = "user://_wastes_demo"
const WORLD_SEED: int = 42
## Enemy -> how far from the player it starts, px.
const ENEMIES: Dictionary[StringName, float] = {
	&"fire_slime": 26.0, &"ember_imp": 70.0, &"scorpion": 28.0, &"ash_wraith": 30.0, &"lava_golem": 40.0,
}
const EFFECTS: Array[StringName] = [StatusEffects.BURNING, StatusEffects.POISONED, StatusEffects.FROZEN,
		StatusEffects.STUNNED, StatusEffects.WET]
const BORDER_SECONDS: float = 12.0

var _main: Node = null
var _kept: Array = []
var _out: String = ""
var _times: Array[String] = ["day", "night"]
var _only: PackedStringArray = PackedStringArray()
var _home: Vector2 = Vector2.ZERO
var _shots: int = 0


func _enter_tree() -> void:
	GameServer.autostart = false
	GameServer.make_friend_codes = false


func _ready() -> void:
	var border: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--border":
			border = true
		elif arg.begins_with("--stages="):
			_only = arg.trim_prefix("--stages=").split(",", false)
		elif arg.begins_with("--time="):
			_times = [arg.trim_prefix("--time=")]
	_kept = [GameSettings.path, GameSettings.settings, GameServer.token_path, GameServer.store]
	DirAccess.make_dir_recursive_absolute(FOLDER)
	GameSettings.path = FOLDER.path_join("settings.cfg")
	GameSettings.settings = SettingsModel.new()
	GameSettings.settings.tutorial_hints = false
	GameServer.token_path = FOLDER.path_join("token.bin")
	GameServer.store = SaveStore.new(FOLDER.path_join("worlds"))
	GameServer.new_game("", WORLD_SEED)
	var state: GameState = GameServer.state
	state.world.enemy_spawning = false
	LairBoss.mark_defeated(state, ContentDB.enemy(&"dragon"))
	_home = LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST)
	var player: PlayerState = state.players[1]
	_equip(player)
	player.position = _edge_spot(state)
	_set_time("day")
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await _seconds(0.3)
	if border:
		await _run_border()
	elif not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
		await _play_stages()
	else:
		return
	get_tree().quit()


func _exit_tree() -> void:
	for entry: Dictionary in GameServer.store.list_worlds():
		GameServer.store.delete_world(str(entry["slug"]))
	for path: String in [GameServer.store.root, GameSettings.path, GameServer.token_path, FOLDER]:
		DirAccess.remove_absolute(path)
	GameSettings.path = _kept[0]
	GameSettings.settings = _kept[1]
	GameServer.token_path = _kept[2]
	GameServer.store = _kept[3]


# --- Helpers -------------------------------------------------------------------------

func _equip(player: PlayerState) -> void:
	player.level = 16
	player.max_hp = 250
	player.hp = 250
	player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	player.hotbar_index = 0


func _seconds(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	_shots += 1


func _set_time(time: String) -> void:
	@warning_ignore("integer_division")
	GameServer.state.clock.tick_in_day = ClockState.TICKS_PER_DAY / 4 if time == "day" else ClockState.TICKS_PER_DAY * 5 / 6


func _wants(stage: String) -> bool:
	return _only.is_empty() or _only.has(stage)


func _move_player(feet: Vector2) -> void:
	GameServer.state.players[1].position = feet
	(_main.get("controller") as PlayerController).sync_from_state()


func _clear() -> void:
	var state: GameState = GameServer.state
	for id: int in state.entities.keys():
		state.entities.erase(id)
	state.world.burning_ground.clear()
	state.players[1].effects.clear()
	state.players[1].hp = state.players[1].max_hp


func _enemy(id: StringName, at: Vector2, asleep: bool = false) -> EntityState:
	var entity: EntityState = Enemies.spawn(GameServer.state, id, at)
	if asleep:
		EnemyAI.set_num(entity, EnemyAI.KEY_UNTIL, float(GameServer.state.tick + 100000))
	return entity


## The free tile whose screen shows the most different things of the wastes.
func _best_view(state: GameState) -> Vector2:
	var best: Vector2 = _home
	var best_score: int = -1
	var map: WorldMap = state.world.map
	for y: int in range(10, map.height - 10, 3):
		for x: int in range(16, map.width - 16, 3):
			if map.terrain_at(Vector2i(x, y)) != Terrain.ASH or map.nodes.has(Vector2i(x, y)):
				continue
			var seen: Dictionary[StringName, int] = {}
			for j: int in range(-7, 8):
				for i: int in range(-13, 14):
					var tile: Vector2i = Vector2i(x + i, y + j)
					var what: StringName = map.nodes.get(tile, Terrain.name_of(map.terrain_at(tile)))
					seen[what] = seen.get(what, 0) + 1
			var score: int = 0
			for what: StringName in [&"charred_tree", &"obsidian_rock", &"sulfur_vent", &"fire_flower"]:
				score += mini(seen.get(what, 0), 4) * 6
			for what: StringName in [&"lava", &"basalt", &"ash"]:
				score += mini(seen.get(what, 0), 60)
			if score > best_score:
				best_score = score
				best = DevPaths.stand_position(Vector2i(x, y))
	return best


## A free tile of ash next to grass, forest or sand with free ground to the east and west.
func _edge_spot(state: GameState) -> Vector2:
	var map: WorldMap = state.world.map
	for y: int in range(10, map.height - 10):
		for x: int in range(24, map.width - 24):
			if map.terrain_at(Vector2i(x, y)) != Terrain.ASH or not Terrain.is_land(map.terrain_at(Vector2i(x - 1, y))) \
					or Terrain.is_wastes(map.terrain_at(Vector2i(x - 1, y))):
				continue
			var free: bool = true
			for i: int in range(-20, 21):
				var tile: Vector2i = Vector2i(x + i, y)
				free = free and not map.nodes.has(tile) and Terrain.is_land(map.terrain_at(tile)) \
						and map.terrain_at(tile) != Terrain.LAVA
			if free:
				return DevPaths.stand_position(Vector2i(x, y))
	return _home


# --- Stages --------------------------------------------------------------------------

func _play_stages() -> void:
	var state: GameState = GameServer.state
	for time: String in _times:
		_set_time(time)
		if _wants("land"):
			_clear()
			for spot: Vector2 in [_best_view(state), _edge_spot(state),
					WorldMap.tile_to_world(WorldMap.entrance_tile(state.world.map.lair_rect(WorldGen.LAIR_DRAGON_NEST)))]:
				_move_player(spot)
				await _seconds(1.5)
				await _shot("land_%s_%d" % [time, _shots])
		for id: StringName in ENEMIES:
			if _wants(String(id)):
				await _play_enemy(id, time)
		if _wants("effects"):
			await _play_effects(time)
		if _wants("strikes"):
			await _play_strikes(time)
		if _wants("things"):
			await _play_things(time)
	print("wastes_demo: %d pictures in %s" % [_shots, _out])


## Idle, then for each attack: wind-up early and late, the strike and after it; then a hit
## and the death.
func _play_enemy(id: StringName, time: String) -> void:
	_clear()
	var side: float = ENEMIES[id]
	_move_player(_home + Vector2(-side * 0.5, 0))
	var enemy: EntityState = _enemy(id, _home + Vector2(side * 0.5, 0))
	var n: int = 0
	for attack: int in Enemies.def_of(enemy).attacks.size():
		EnemyAI.set_num(enemy, EnemyAI.KEY_NEXT_ATTACK, float(attack))
		var waited: int = 0
		while enemy.ai_state != EnemyAI.STATE_WINDUP and waited < 600:
			waited += 1
			GameServer.state.players[1].hp = 250
			await get_tree().process_frame
		await _seconds(0.12)
		n += 1
		await _shot("%s_%s_%d" % [id, time, n])
		while enemy.ai_state == EnemyAI.STATE_WINDUP and EnemyAI.get_int(enemy, EnemyAI.KEY_WINDUP_LEFT) > 2:
			await get_tree().process_frame
		n += 1
		await _shot("%s_%s_%d" % [id, time, n])
		while enemy.ai_state == EnemyAI.STATE_WINDUP:
			await get_tree().process_frame
		await _seconds(0.08)
		n += 1
		await _shot("%s_%s_%d" % [id, time, n])
		await _seconds(0.3)
		n += 1
		await _shot("%s_%s_%d" % [id, time, n])
	GameServer.call(&"_dispatch", StatusEffects.hurt(GameServer.state, enemy, 5, 1, StatusEffects.POISONED))
	await _seconds(0.1)
	await _shot("%s_%s_hurt" % [id, time])
	enemy.hp = 1
	GameServer.call(&"_dispatch", StatusEffects.hurt(GameServer.state, enemy, 5, 1, StatusEffects.POISONED))
	for i: int in 3:
		await _seconds(0.15)
		await _shot("%s_%s_dead_%d" % [id, time, i + 1])


## Five columns, one effect each: a small body, a big one, and the player with one of them.
func _play_effects(time: String) -> void:
	_clear()
	GameServer.state.players[1].fainted = true
	GameServer.state.players[1].faint_ticks_left = 100000
	_move_player(_home + Vector2(0, 40))
	var bodies: Array[EntityState] = []
	for i: int in EFFECTS.size():
		var x: float = -100.0 + 50.0 * float(i)
		for body: EntityState in [_enemy(&"goblin", _home + Vector2(x, -30), true), _enemy(&"yeti", _home + Vector2(x, 14), true)]:
			body.effects[EFFECTS[i]] = Vector2i(400, 1)
			body.hp = 900
			bodies.append(body)
	await _seconds(0.9)
	await _shot("effects_%s_1" % time)
	await _seconds(0.5)
	await _shot("effects_%s_2" % time)
	GameServer.state.players[1].fainted = false
	_clear()
	for i: int in EFFECTS.size():
		GameServer.state.players[1].effects.clear()
		GameServer.state.players[1].hp = 250
		GameServer.state.players[1].effects[EFFECTS[i]] = Vector2i(100, 0)
		await _seconds(1.1)
		await _shot("effects_%s_player_%d" % [time, i + 1])


## The circles of lightning, a meteor and a blast, on lava, ash and basalt.
func _play_strikes(time: String) -> void:
	_clear()
	var state: GameState = GameServer.state
	var middle: Vector2 = _best_view(state)
	_move_player(middle)
	await _seconds(0.5)
	var events: Array[GameEvent] = [
		Strikes.mark(state, Strikes.METEOR, middle + Vector2(-60, -50), Meteors.RADIUS_PX, Meteors.WARN_TICKS, 1),
		Strikes.mark(state, Strikes.LIGHTNING, middle + Vector2(70, 10), Strikes.LIGHTNING_RADIUS_PX, Strikes.LIGHTNING_TICKS, 1),
		Strikes.mark(state, Strikes.BLAST, middle + Vector2(-20, 70), Elites.BLAST_RADIUS_PX, Elites.BLAST_TICKS, 1),
	]
	GameServer.call(&"_dispatch", events)
	for i: int in 3:
		await _seconds(0.45)
		await _shot("strikes_%s_%d" % [time, i + 1])


## Dragon armour on the player, the trophy, an egg beside a campfire and a small dragon.
func _play_things(time: String) -> void:
	_clear()
	var state: GameState = GameServer.state
	var tile: Vector2i = WorldMap.world_to_tile(_home)
	state.players[1].equipment = {&"armor": &"dragon_armor"}
	_move_player(DevPaths.stand_position(tile))
	var events: Array[GameEvent] = []
	events.append(Structures.place(state, ContentDB.structure(&"dragon_egg"), tile + Vector2i(3, 0), 1))
	events.append(Structures.place(state, ContentDB.structure(&"campfire"), tile + Vector2i(4, 1), 1))
	events.append(Structures.place(state, ContentDB.structure(&"trophy_dragon"), tile + Vector2i(-4, 0), 1))
	GameServer.call(&"_dispatch", events)
	Animals.spawn(state, &"baby_dragon", _home + Vector2(-26, 14), 1)
	for i: int in 3:
		await _seconds(0.7)
		await _shot("things_%s_%d" % [time, i + 1])
	state.players[1].equipment = {}


# --- Border --------------------------------------------------------------------------

func _run_border() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var start: Vector2 = _edge_spot(GameServer.state)
	_move_player(start + Vector2(-280, 0))
	await _seconds(2.0)
	var times: PackedFloat32Array = PackedFloat32Array()
	var began: int = Time.get_ticks_msec()
	var last: int = Time.get_ticks_usec()
	var way: int = 1
	Input.action_press(&"sprint_dodge")
	while Time.get_ticks_msec() - began < int(BORDER_SECONDS * 1000.0):
		var player: PlayerState = GameServer.state.players[1]
		player.stamina = player.max_stamina
		if player.position.x > start.x + 280.0:
			way = -1
		elif player.position.x < start.x - 280.0:
			way = 1
		Input.action_release(&"move_left" if way > 0 else &"move_right")
		Input.action_press(&"move_right" if way > 0 else &"move_left")
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	times.sort()
	@warning_ignore("integer_division")
	print("wastes_demo border: %d frames, median %.2f ms, 99%% %.2f, longest %.2f; at %s of %s" % [times.size(),
			times[times.size() / 2], times[int(times.size() * 0.99)], times[times.size() - 1],
			GameServer.state.players[1].position, start])
