extends Node
## Dev scene for the dragon fight (SPEC 11.6): the real game scene in the arena of an unsaved
## world, temporary settings and token, no friend codes, nothing on the network.
##
## - Played normally: the dragon waits, the player has good gear.
## - `-- --out=<folder>`: every attack at its warning, its strike and after it, by day and
##   night, on basalt and with lava around; named <stage>_<day|night>_<n>.png, then quits.
##   Run it windowed with --fixed-fps 60; --stages=claw,breath and --time=night pick some.
## - `-- --fight=<folder>`: a careful bot (DragonDemoBot) plays the whole fight
##   in real time with real commands; a picture every few seconds.
## - `-- --bench`: 4 players, helpers and burning ground; prints the milliseconds.
## Dev only: views never write state like this.

const MAIN_SCENE: String = "res://main.tscn"
const FOLDER: String = "user://_dragon_demo"
const WORLD_SEED: int = 42
const FRIENDS: Array[String] = ["Ann", "Ben", "Cat"]

var _main: Node = null
var _kept: Array = []
var _out: String = ""
var _times: Array[String] = ["day", "night"]
var _only: PackedStringArray = PackedStringArray()
var _dragon: EntityState = null
var _home: Vector2 = Vector2.ZERO
var _fighter: DragonDemoBot = null
var _shots: int = 0


func _enter_tree() -> void:
	GameServer.autostart = false
	GameServer.make_friend_codes = false


func _ready() -> void:
	var mode: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
			mode = "stages"
		elif arg.begins_with("--fight="):
			_out = arg.trim_prefix("--fight=")
			mode = "fight"
		elif arg == "--bench":
			mode = "bench"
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
	_home = LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST)
	var player: PlayerState = state.players[1]
	_equip(player)
	player.position = _home + Vector2(0, -100)
	_set_time("day")
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	if mode == "bench":
		for i: int in FRIENDS.size():
			var friend: PlayerState = PlayerState.from_dict(player.to_dict())
			friend.id = i + 2
			friend.name = FRIENDS[i]
			friend.position = _home + Vector2(-60 + 60 * i, -70)
			state.players[friend.id] = friend
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await _seconds(0.3)
	_dragon = LairBoss.living_boss(state, &"dragon")
	match mode:
		"stages":
			await _play_stages()
		"fight":
			await _play_fight()
		"bench":
			await _bench()
		_:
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


## A frost sword and shield, dragon-proof enough, and potions.
func _equip(player: PlayerState) -> void:
	player.level = 16
	player.stats = {&"str": 20, &"def": 15, &"vit": 20, &"agi": 10}
	player.max_hp = 250
	player.hp = 250
	player.inventory.set_slot(0, ItemStack.new(&"frost_sword", 1))
	player.inventory.set_slot(1, ItemStack.new(&"health_potion", 5))
	player.equipment = {&"armor": &"iron_armor", &"shield": &"frost_shield"}
	player.hotbar_index = 0


# --- Helpers -------------------------------------------------------------------------

func _seconds(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()


func _ticks(count: int) -> void:
	var goal: int = GameServer.state.tick + count
	while GameServer.state.tick < goal:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	_shots += 1


func _set_time(time: String) -> void:
	@warning_ignore("integer_division")
	GameServer.state.clock.tick_in_day = ClockState.TICKS_PER_DAY / 4 if time == "day" else ClockState.TICKS_PER_DAY * 5 / 6


func _heal() -> void:
	for id: int in GameServer.state.players:
		GameServer.state.players[id].hp = GameServer.state.players[id].max_hp
		GameServer.state.players[id].effects.clear()


# --- Stages --------------------------------------------------------------------------

func _wants(stage: String) -> bool:
	return _only.is_empty() or _only.has(stage)


func _reset(share: float, feet: Vector2) -> void:
	var state: GameState = GameServer.state
	for id: int in state.entities.keys():
		if state.entities[id].kind == EntityState.KIND_ENEMY and id != _dragon.id:
			state.entities.erase(id)
	state.world.burning_ground.clear()
	_heal()
	_dragon.position = _home
	_dragon.hp = roundi(float(Enemies.max_hp(_dragon)) * share)
	_dragon.ai.erase(DragonSystem.KEY_MARKS)
	EnemyAI.set_num(_dragon, EnemyAI.KEY_LAST_HP, float(_dragon.hp))
	EnemyAI.set_num(_dragon, EnemyAI.KEY_READY_TICK, 0.0)
	EnemyAI.set_num(_dragon, DragonSystem.KEY_NEXT_FLIGHT, float(state.tick + 100000))
	_move_player(feet)


func _move_player(feet: Vector2) -> void:
	GameServer.state.players[1].position = feet
	(_main.get("controller") as PlayerController).sync_from_state()


## Waits until an area of `attack` is announced, then pictures of it early, late, at the
## strike and after it.
func _attack(stage: String, time: String, attack: StringName, index: int) -> void:
	EnemyAI.set_num(_dragon, DragonSystem.KEY_ROTATION, float(index))
	_dragon.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_CHASE)
	_dragon.ai_state = EnemyAI.STATE_CHASE
	EnemyAI.set_num(_dragon, EnemyAI.KEY_TARGET, 1.0)
	var area: DangerRules.Area = await _area(attack, 0.35)
	if area == null:
		print("no %s" % attack)
		return
	await _shot("%s_%s_1" % [stage, time])
	area = await _area(attack, 0.85)
	await _shot("%s_%s_2" % [stage, time])
	while await _area(attack, 0.0, 1) != null:
		pass
	await _seconds(0.07)
	await _shot("%s_%s_3" % [stage, time])
	await _seconds(0.2)
	await _shot("%s_%s_4" % [stage, time])
	await _seconds(0.5)
	await _shot("%s_%s_5" % [stage, time])


## The first area of `attack` once it is `progress` full, null after `frames` frames.
func _area(attack: StringName, progress: float, frames: int = 600) -> DangerRules.Area:
	for i: int in frames:
		await get_tree().process_frame
		_heal()
		for area: DangerRules.Area in DangerRules.areas_of(_dragon, GameServer.state.tick, GameServer.tick_fraction()):
			if area.attack_id == attack and area.progress >= progress:
				return area
	return null


func _play_stages() -> void:
	for time: String in _times:
		_set_time(time)
		if _wants("sleep"):
			_reset(1.0, _home + Vector2(0, -60))
			GameServer.state.players[1].fainted = true
			GameServer.state.players[1].faint_ticks_left = 100000
			_dragon.ai[EnemyAI.KEY_TARGET] = 0.0
			_dragon.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_IDLE)
			_dragon.ai_state = EnemyAI.STATE_IDLE
			EnemyAI.set_num(_dragon, EnemyAI.KEY_UNTIL, float(GameServer.state.tick + 10000))
			await _seconds(1.6)
			await _shot("sleep_%s_1" % time)
			GameServer.state.players[1].fainted = false
			await _seconds(0.8)
			await _shot("sleep_%s_2" % time)
		if _wants("claw"):
			_reset(1.0, _home + Vector2(-30, 10))
			await _attack("claw", time, DragonSystem.CLAW, 0)
		if _wants("tail"):
			_reset(1.0, _home + Vector2(20, -30))
			await _attack("tail", time, DragonSystem.TAIL, 2)
		if _wants("breath"):
			_reset(0.6, _home + Vector2(-50, -30))
			await _attack("breath", time, DragonSystem.BREATH, 0)
		if _wants("flight"):
			_reset(0.3, _home + Vector2(40, -60))
			EnemyAI.set_num(_dragon, DragonSystem.KEY_NEXT_FLIGHT, 0.0)
			_dragon.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_CHASE)
			_dragon.ai_state = EnemyAI.STATE_CHASE
			EnemyAI.set_num(_dragon, EnemyAI.KEY_TARGET, 1.0)
			while _dragon.ai_state != DragonSystem.STATE_TAKEOFF:
				await get_tree().process_frame
			await _seconds(0.8)
			await _shot("takeoff_%s" % time)
			await _attack("ball", time, DragonSystem.FIREBALL, 0)
			while _dragon.ai_state != DragonSystem.STATE_LANDING:
				await get_tree().process_frame
				_heal()
			GameServer.state.world.burning_ground.clear()
			_move_player(_home + Vector2(30, -40))
			await _attack("land", time, DragonSystem.SHOCKWAVE, 0)
			await _seconds(0.5)
			await _shot("land_%s_6" % time)
	if _wants("death"):
		_reset(0.01, _home + Vector2(-30, 14))
		_dragon.hp = 1
		await _seconds(0.3)
		var events: Array[GameEvent] = StatusEffects.hurt(GameServer.state, _dragon, 5, 1, StatusEffects.POISONED)
		GameServer.call(&"_dispatch", events)
		for i: int in 6:
			await _seconds(0.42)
			await _shot("death_%d" % (i + 1))
	print("dragon_demo: %d pictures in %s" % [_shots, _out])


# --- The whole fight -----------------------------------------------------------------

func _play_fight() -> void:
	_fighter = DragonDemoBot.new(_main.get("controller") as PlayerController, _dragon)
	GameServer.event.connect(_fighter.note)
	var began: int = GameServer.state.tick
	var next_shot: float = 1.0
	var time: float = 0.0
	var slowest: float = 0.0
	var fx: WastesFx = _main.get("wastes_fx") as WastesFx
	var cost: int = 0
	var frames: int = 0
	while _dragon.hp > 0 and time < 420.0:
		await get_tree().process_frame
		_fighter.act(GameServer.state)
		time += get_process_delta_time()
		cost += fx.update_usec
		frames += 1
		if frames > 60:
			slowest = maxf(slowest, float(fx.update_usec) / 1000.0)
		if time >= next_shot:
			next_shot += 6.0
			await _shot("fight_%03d_p%d_%s" % [int(time), DragonSystem.phase_of(_dragon), _dragon.ai_state])
	_fighter.release()
	for i: int in 5:
		await _shot("fight_end_%d" % i)
		await _seconds(0.5)
	print("dragon_demo: fight over after %.0f s, dragon hp %d, faints %d, hits taken %d, update %.2f ms (slowest %.2f)" % [
			float(GameServer.state.tick - began) / 20.0, _dragon.hp, _fighter.faints, _fighter.hits_taken, float(cost) / float(maxi(frames, 1)) / 1000.0, slowest])


# --- Bench ---------------------------------------------------------------------------

func _bench() -> void:
	var state: GameState = GameServer.state
	_set_time("night")
	_reset(0.3, _home + Vector2(40, -60))
	EnemyAI.set_num(_dragon, DragonSystem.KEY_NEXT_FLIGHT, 0.0)
	_dragon.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_CHASE)
	_dragon.ai_state = EnemyAI.STATE_CHASE
	EnemyAI.set_num(_dragon, EnemyAI.KEY_TARGET, 1.0)
	var fx: WastesFx = _main.get("wastes_fx") as WastesFx
	var costs: PackedFloat32Array = PackedFloat32Array()
	FxCanvas.draw_usec = 0
	var most_fire: int = 0
	var most_areas: int = 0
	for i: int in 1800:
		await get_tree().process_frame
		_heal()
		if i % 40 == 0:
			for id: int in state.players:
				StatusEffects.apply(state.players[id], StatusEffects.BURNING, 40)
		costs.append(float(fx.update_usec) / 1000.0)
		most_fire = maxi(most_fire, fx.burning.count())
		most_areas = maxi(most_areas, fx.danger.count())
	costs.sort()
	var sum: float = 0.0
	for cost: float in costs:
		sum += cost
	print("dragon_demo bench: update avg %.3f ms, 99%% %.3f, max %.3f; pools drawn %.3f ms/frame (all FxCanvas); most fire tiles %d, areas %d; fps %d" % [
			sum / float(costs.size()), costs[int(costs.size() * 0.99)], costs[costs.size() - 1],
			float(FxCanvas.draw_usec) / 1000.0 / float(costs.size()), most_fire, most_areas, Engine.get_frames_per_second()])
