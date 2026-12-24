extends Node
## Dev scene for the weapons, potions and skills of version 2.0 (SPEC 11.7) and their effects
## (src/game/weapons/): one stage after the other on a cleared field, with real commands, by
## day and at night. Unsaved world, temporary settings and token, no friend codes, nothing on
## the network.
##
## - Played normally it is a test bed: every weapon, potion and crystal is in the bag and
##   dummies stand around.
## - `-- --out=<folder>` plays the stages and writes pictures at the moments of each, named
##   <stage>_<day|night>_<n>.png, then quits. Run it windowed with --fixed-fps 60:
##     tools/godot.sh --path . --fixed-fps 60 res://src/game/dev/weapons_demo.tscn -- --out=C:/some/folder --stages=bomb,fire --time=night
## - `-- --bench`: 6 players and 40 enemies with everything going off at once; prints the
##   milliseconds of WeaponFx.update() and the drawing of its pools and quits.
## Dev only: views never write state like this.

const MAIN_SCENE: String = "res://main.tscn"
const FOLDER: String = "user://_weapons_demo"
const WORLD_SEED: int = 42
const NO_SYSTEMS: Array[StringName] = [&"EnemyAISystem", &"SpawnSystem", &"AnimalSystem"]
## The cleared field and the places the player stands on: free ground, and among trees.
const AREA: Vector2i = Vector2i(76, 24)
const OPEN_SPOT: Vector2i = Vector2i(17, 12)
const WOOD_SPOT: Vector2i = Vector2i(56, 12)
## Nodes around WOOD_SPOT.
const WOOD: Dictionary[Vector2i, StringName] = {
	Vector2i(5, 0): &"oak_tree", Vector2i(6, 1): &"rock", Vector2i(5, 2): &"berry_bush", Vector2i(7, 0): &"oak_tree",
	Vector2i(6, -1): &"rock", Vector2i(-6, 0): &"oak_tree", Vector2i(-2, -5): &"rock", Vector2i(-2, -3): &"rock",
	Vector2i(-2, -4): &"iron_rock", Vector2i(2, 4): &"berry_bush", Vector2i(3, 4): &"berry_bush",
	Vector2i(4, 4): &"fiber_grass", Vector2i(5, 4): &"berry_bush", Vector2i(6, 4): &"berry_bush",
}
const BAG: Array[StringName] = [&"fire_staff", &"ice_staff", &"lightning_staff", &"bomb", &"boomerang", &"crossbow", &"war_hammer",
		&"star_sword", &"grapple_hook", &"star_pickaxe", &"mana_crystal", &"arrow", &"speed_potion", &"strength_potion",
		&"fire_potion", &"invisibility_potion", &"giant_potion", &"health_potion"]
const FRIENDS: Array[String] = ["Ann", "Ben", "Cat", "Dan", "Eve"]
const BENCH_ENEMIES: int = 40
const BENCH_FRAMES: int = 600


## One stage: who stands where, what happens when, and when the pictures are taken.
class Stage:
	extends RefCounted
	var id: String = ""
	var in_wood: bool = false
	var enemies: Array[Array] = []
	var item: StringName = &""
	var buff: StringName = &""
	## Skill in the first slot.
	var skill: StringName = &""
	var friends: int = 0
	## Aim of the hook preview, px from the player's feet.
	var point: Vector2 = Vector2.INF
	## [seconds, what to do].
	var acts: Array[Array] = []
	var shots: Array[float] = []


var _main: Node = null
var _kept: Array = []
var _origin: Vector2i = Vector2i.ZERO
var _out: String = ""
var _times: Array[String] = ["day", "night"]
var _only: PackedStringArray = PackedStringArray()
var _bench: bool = false
var _stages: Array[Stage] = []
var _at: int = -1
var _t: float = 0.0
var _run: int = 0
var _shot: int = 0
var _act: int = 0
var _busy: bool = false
var _costs: PackedFloat32Array = PackedFloat32Array()
var _frames: int = 0


func _enter_tree() -> void:
	GameServer.autostart = false
	GameServer.make_friend_codes = false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--stages="):
			_only = arg.trim_prefix("--stages=").split(",", false)
		elif arg.begins_with("--time=") and arg != "--time=both":
			_times = [arg.trim_prefix("--time=")]
		elif arg == "--bench":
			_bench = true
	_kept = [GameSettings.path, GameSettings.settings, GameServer.token_path, GameServer.store]
	DirAccess.make_dir_recursive_absolute(FOLDER)
	GameSettings.path = FOLDER.path_join("settings.cfg")
	GameSettings.settings = SettingsModel.new()
	GameServer.token_path = FOLDER.path_join("token.bin")
	GameServer.store = SaveStore.new(FOLDER.path_join("worlds"))
	GameServer.new_game("", WORLD_SEED)
	var state: GameState = GameServer.state
	_remove_systems()
	_clear(state)
	_set_player(state, state.players[1], OPEN_SPOT)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	_make_stages()
	if _bench:
		_start_bench(state)
	elif not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
		_next_stage()
	else:
		for i: int in 6:
			_enemy(state, &"yeti" if i == 0 else &"goblin", OPEN_SPOT, Vector2(60 + 18 * (i % 3), -30 + 26 * i), 400)


func _exit_tree() -> void:
	for entry: Dictionary in GameServer.store.list_worlds():
		GameServer.store.delete_world(str(entry["slug"]))
	for path: String in [GameServer.store.root, GameSettings.path, GameServer.token_path, FOLDER]:
		DirAccess.remove_absolute(path)
	GameSettings.path = _kept[0]
	GameSettings.settings = _kept[1]
	GameServer.token_path = _kept[2]
	GameServer.store = _kept[3]


# --- The field -----------------------------------------------------------------------

func _remove_systems() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if NO_SYSTEMS.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)


func _clear(state: GameState) -> void:
	var map: WorldMap = state.world.map
	_origin = map.spawn_tile - OPEN_SPOT
	_origin = _origin.clamp(Vector2i(2, 2), Vector2i(map.width, map.height) - AREA - Vector2i(2, 2))
	for y: int in AREA.y:
		for x: int in AREA.x:
			var tile: Vector2i = _origin + Vector2i(x, y)
			map.terrain[map.index_of(tile)] = Terrain.GRASS
			map.nodes.erase(tile)
	for id: int in state.entities.keys():
		state.entities.erase(id)
	for offset: Vector2i in WOOD:
		map.nodes[_origin + WOOD_SPOT + offset] = WOOD[offset]


func _set_player(state: GameState, player: PlayerState, spot: Vector2i, item: StringName = &"") -> void:
	player.position = DevPaths.stand_position(_origin + spot)
	player.spawn_point = player.position
	player.facing = Vector2i.RIGHT
	player.level = 30
	player.hp = player.max_hp
	player.stamina = player.max_stamina
	player.buffs.clear()
	player.effects.clear()
	player.skill_ticks.clear()
	player.skill_targets.clear()
	player.skill_cooldowns.clear()
	player.sure_crit_ticks = 0
	player.combo_hits = 0
	player.forced_ticks_left = 0
	player.action_cooldown_ticks = 0
	for i: int in player.inventory.slots.size():
		player.inventory.set_slot(i, null)
	for i: int in BAG.size():
		var def: ItemDef = ContentDB.item(BAG[i])
		player.inventory.set_slot(i, ItemStack.new(BAG[i], mini(def.max_stack, 9)))
	var staff: ItemStack = player.inventory.get_slot(1)
	staff.data[SpecialWeapons.KEY_CHARGES] = 7.0
	player.hotbar_index = 0
	if not item.is_empty():
		var at: int = BAG.find(item)
		if at >= Inventory.HOTBAR_SIZE:
			player.inventory.set_slot(0, player.inventory.get_slot(at))
			player.inventory.set_slot(at, null)
			at = 0
		player.hotbar_index = at
	state.players[player.id] = player


func _friend(state: GameState, id: int, spot: Vector2i, item: StringName) -> PlayerState:
	var player: PlayerState = PlayerState.from_dict(state.players[1].to_dict())
	player.id = id
	player.name = FRIENDS[id - 2]
	_set_player(state, player, spot, item)
	return player


func _enemy(state: GameState, id: StringName, spot: Vector2i, offset: Vector2, hp: int = 9999) -> EntityState:
	var entity: EntityState = Enemies.spawn(state, id, DevPaths.stand_position(_origin + spot) + offset)
	entity.hp = hp
	return entity


# --- The stages ----------------------------------------------------------------------

func _stage(id: String, item: StringName, shots: Array[float]) -> Stage:
	var out: Stage = Stage.new()
	out.id = id
	out.item = item
	out.shots = shots
	_stages.append(out)
	return out


func _attack(aim: Vector2, distance: int = 0) -> Callable:
	return func() -> void: GameServer.submit(AttackCommand.new(aim, distance))


func _skill(aim: Vector2, distance: int = 0) -> Callable:
	return func() -> void: GameServer.submit(UseSkillCommand.new(0, aim, distance))


func _friend_attack(id: int, aim: Vector2, distance: int = 0) -> Callable:
	return func() -> void:
		var cmd: AttackCommand = AttackCommand.new(aim, distance)
		cmd.player_id = id
		GameServer.submit(cmd)


func _walk(action: StringName, on: bool) -> Callable:
	return func() -> void:
		if on:
			Input.action_press(action)
		else:
			Input.action_release(action)


func _drink(item: StringName) -> Callable:
	return func() -> void:
		GameServer.submit(UseItemCommand.new(BAG.find(item)))


func _me() -> PlayerState:
	return GameServer.state.players[1]


func _make_stages() -> void:
	var right: Vector2 = Vector2.RIGHT
	var s: Stage = _stage("bomb", &"bomb", [0.2, 0.42, 0.9, 1.3, 1.36, 1.42, 1.5, 1.7, 2.4])
	s.in_wood = true
	s.enemies = [[&"goblin", Vector2(108, 20)]]
	s.acts = [[0.05, _attack(right, 92)]]
	s = _stage("fire", &"fire_staff", [0.08, 0.2, 0.34, 0.42, 0.5, 0.62])
	s.enemies = [[&"goblin", Vector2(92, 0)], [&"slime", Vector2(104, 14)]]
	s.acts = [[0.05, _attack(right)]]
	s = _stage("ice", &"ice_staff", [0.08, 0.18, 0.28, 0.38, 0.48])
	s.enemies = [[&"goblin", Vector2(80, 0)], [&"slime", Vector2(74, 30)]]
	s.acts = [[0.05, _attack(right)]]
	s = _stage("lightning", &"lightning_staff", [0.08, 0.13, 0.18, 0.25, 0.32])
	s.enemies = [[&"goblin", Vector2(64, -6)], [&"slime", Vector2(106, 14)], [&"goblin", Vector2(140, -18)]]
	s.acts = [[0.0, func() -> void: _wet(1)], [0.05, _attack(right)]]
	s = _stage("lightning_miss", &"lightning_staff", [0.1, 0.18])
	s.acts = [[0.05, _attack(Vector2(1, -0.6).normalized())]]
	s = _stage("empty", &"fire_staff", [0.12, 0.25, 0.5])
	s.acts = [[0.0, func() -> void: _empty_staff()], [0.05, _attack(right)]]
	s = _stage("boomerang", &"boomerang", [0.12, 0.3, 0.52, 0.7, 0.95, 1.1])
	s.enemies = [[&"goblin", Vector2(60, 0)]]
	s.acts = [[0.05, _attack(right)]]
	s = _stage("crossbow", &"crossbow", [0.08, 0.14, 0.22, 0.28])
	s.enemies = [[&"goblin", Vector2(86, 0)]]
	s.acts = [[0.05, _attack(right)]]
	s = _stage("hammer", &"war_hammer", [0.08, 0.14, 0.22, 0.32, 0.7, 1.2])
	s.enemies = [[&"goblin", Vector2(22, 2)], [&"slime", Vector2(-20, 8)]]
	s.acts = [[0.05, _attack(right)]]
	s = _stage("star_sword", &"star_sword", [0.12, 0.65, 1.18, 1.26, 1.34, 1.42])
	s.enemies = [[&"yeti", Vector2(16, 2)], [&"goblin", Vector2(96, 0)]]
	s.acts = [[0.05, _attack(right)], [0.6, _attack(right)], [1.15, _attack(right)]]
	s = _stage("pickaxe", &"star_pickaxe", [0.08, 0.16, 0.28])
	s.in_wood = true
	s.acts = [[0.0, func() -> void: _stand(Vector2i(-2, -2))],
			[0.05, func() -> void: GameServer.submit(GatherCommand.new(_origin + WOOD_SPOT + Vector2i(-2, -3)))]]
	s = _stage("hook_tree", &"grapple_hook", [0.1, 0.32, 0.4, 0.47, 0.56, 0.66, 0.76])
	s.in_wood = true
	s.point = Vector2(84, -6)
	s.acts = [[0.27, _attack(Vector2(84, -6).normalized())]]
	s = _stage("hook_enemy", &"grapple_hook", [0.1, 0.32, 0.4, 0.5, 0.62, 0.72])
	s.enemies = [[&"goblin", Vector2(88, -10)]]
	s.point = Vector2(88, -14)
	s.acts = [[0.27, _attack(Vector2(88, -10).normalized())]]
	s = _stage("hook_none", &"grapple_hook", [0.1, 0.45])
	s.point = Vector2(70, 40)
	s.acts = [[0.27, _attack(Vector2(70, 40).normalized())]]
	for kind: Array in [["speed", &"speed_potion"], ["strength", &"strength_potion"], ["fire_proof", &"fire_potion"],
			["invisible", &"invisibility_potion"]]:
		s = _stage(kind[0] as String, &"star_sword", [0.12, 0.28, 0.9, 1.25, 1.4])
		s.friends = 1 if kind[0] == "invisible" else 0
		s.acts = [[0.05, _drink(kind[1] as StringName)], [0.7, _walk(&"move_right", true)], [1.7, _walk(&"move_right", false)]]
	s = _stage("giant", &"war_hammer", [0.08, 0.13, 0.18, 0.24, 0.4, 0.9, 1.3, 1.7, 2.4, 2.5, 2.65])
	s.in_wood = true
	s.enemies = [[&"goblin", Vector2(-40, 6)]]
	s.acts = [[0.0, func() -> void: _stand(Vector2i(0, 4))], [0.05, _drink(&"giant_potion")], [0.5, _walk(&"move_right", true)],
			[2.2, _walk(&"move_right", false)], [2.35, _attack(right)]]
	s = _stage("shrink", &"star_sword", [0.2, 0.3, 0.36, 0.42, 0.5])
	s.buff = &"giant"
	s.acts = [[0.05, func() -> void: _me().buffs[&"giant"] = 3]]
	s = _stage("whirlwind", &"star_sword", [0.12, 0.2, 0.28, 0.9, 1.6])
	s.skill = &"whirlwind"
	s.enemies = [[&"goblin", Vector2(20, 2)], [&"slime", Vector2(-18, 10)]]
	s.acts = [[0.05, _skill(right)], [0.4, _walk(&"move_right", true)], [1.4, _walk(&"move_right", false)]]
	s = _stage("meteor", &"star_sword", [0.12, 0.4, 0.6, 0.75, 0.86, 0.92, 1.0, 1.1, 1.4, 2.6])
	s.skill = &"meteor_strike"
	s.enemies = [[&"goblin", Vector2(80, 0)], [&"goblin", Vector2(100, 12)]]
	s.acts = [[0.05, _skill(right, 88)]]
	s = _stage("skills", &"star_sword", [0.4, 0.7, 1.0, 1.4])
	s.skill = &"shadow_step"
	s.enemies = [[&"goblin", Vector2(90, 0)]]
	s.acts = [[0.05, _skill(right)], [0.1, _show_skills(&"whirlwind")], [0.5, _show_skills(&"meteor_strike")],
			[0.8, _show_skills(&"shadow_step")], [1.1, func() -> void: (_main.get("panels") as PanelManager).close()]]
	s = _stage("shadow", &"star_sword", [0.08, 0.14, 0.2, 0.3, 0.6, 0.9])
	s.skill = &"shadow_step"
	s.enemies = [[&"goblin", Vector2(80, 0)]]
	s.acts = [[0.05, _skill(right)], [0.8, _attack(Vector2.LEFT)]]
	s = _stage("friends", &"star_sword", [0.2, 0.5, 0.9, 1.32, 1.45])
	s.friends = 4
	s.enemies = [[&"goblin", Vector2(70, 0)], [&"yeti", Vector2(100, -20)]]
	s.acts = [[0.05, func() -> void: _busy_friends()], [0.1, _friend_attack(2, right, 80)], [0.4, _friend_attack(3, right)]]


func _wet(count: int) -> void:
	var ids: Array = GameServer.state.entities.keys()
	for i: int in mini(count, ids.size()):
		StatusEffects.apply(GameServer.state.entities[ids[i]], StatusEffects.WET, 200, 1)


func _empty_staff() -> void:
	var bag: Inventory = _me().inventory
	bag.remove(&"mana_crystal", bag.count_of(&"mana_crystal"))
	GameServer.inventory_changed.emit(1)


func _busy_friends() -> void:
	var state: GameState = GameServer.state
	for buff: Array in [[4, &"giant"], [5, &"invisible"], [2, &"strength"], [3, &"fire_proof"]]:
		state.players[buff[0]].buffs[buff[1]] = 200
	state.players[4].skill_slots[0] = &"whirlwind"
	var spin: UseSkillCommand = UseSkillCommand.new(0, Vector2.RIGHT)
	spin.player_id = 4
	GameServer.submit(spin)


## The skills in the character screen, `picked` chosen; the one in the first slot cools down.
func _show_skills(picked: StringName) -> Callable:
	return func() -> void:
		var panels: PanelManager = _main.get("panels") as PanelManager
		if panels.open_panel() != PanelRules.CHARACTER:
			panels.open(PanelRules.CHARACTER)
		panels.character_panel.pick(picked)


func _stand(offset: Vector2i) -> void:
	var spot: Vector2i = WOOD_SPOT + offset
	_me().position = DevPaths.stand_position(_origin + spot)
	GameServer.position_corrected.emit(1, _me().position)


func _next_stage() -> void:
	_at += 1
	while _at < _stages.size() and not _only.is_empty() and not _only.has(_stages[_at].id):
		_at += 1
	if _at >= _stages.size():
		_at = -1
		_run += 1
		if _run >= _times.size():
			print("weapons_demo: done")
			get_tree().quit()
			return
		_next_stage()
		return
	var stage: Stage = _stages[_at]
	var state: GameState = GameServer.state
	state.clock.tick_in_day = ClockState.ticks_at(12 if _times[_run] == "day" else 23, 0)
	state.entities.clear()
	for id: int in state.players.keys():
		if id != 1:
			state.players.erase(id)
	for offset: Vector2i in WOOD:
		var tile: Vector2i = _origin + WOOD_SPOT + offset
		if state.world.is_node_depleted(tile) or state.world.node_state.has(tile):
			state.world.node_state.erase(tile)
			state.world.removed_nodes.erase(tile)
			GameServer.node_regrown.emit(tile, WOOD[offset])
	var spot: Vector2i = WOOD_SPOT if stage.in_wood else OPEN_SPOT
	_set_player(state, _me(), spot, stage.item)
	if not stage.buff.is_empty():
		_me().buffs[stage.buff] = 400
	_me().skill_slots[0] = stage.skill
	for i: int in stage.friends:
		_friend(state, 2 + i, spot + ([Vector2i(-3, -3), Vector2i(-3, 3), Vector2i(3, 4), Vector2i(3, -4)] as Array[Vector2i])[i],
				([&"bomb", &"fire_staff", &"star_sword", &"grapple_hook"] as Array[StringName])[i])
	for enemy: Array in stage.enemies:
		_enemy(state, enemy[0] as StringName, spot, enemy[1] as Vector2)
	var fx: WeaponFx = _main.get("weapon_fx") as WeaponFx
	fx.aim_override = _me().position + stage.point if stage.point.is_finite() else Vector2.INF
	GameServer.position_corrected.emit(1, _me().position)
	GameServer.inventory_changed.emit(1)
	(_main.get("hud") as Hud).rebind()
	(_main.get("combat_views") as CombatViews).projectiles.resync()
	fx.resync()
	_t = -0.5
	_act = 0
	_shot = 0


func _process(delta: float) -> void:
	if _bench:
		_bench_frame()
		return
	if _out.is_empty() or _at < 0 or _busy:
		return
	_t += delta
	var stage: Stage = _stages[_at]
	while _act < stage.acts.size() and _t >= (stage.acts[_act][0] as float):
		(stage.acts[_act][1] as Callable).call()
		_act += 1
	if _shot < stage.shots.size():
		if _t >= stage.shots[_shot]:
			_save("%s_%s_%d" % [stage.id, _times[_run], _shot])
			_shot += 1
	elif _act >= stage.acts.size():
		_next_stage()


func _save(file: String) -> void:
	_busy = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(file + ".png"))
	_busy = false


# --- The bench -----------------------------------------------------------------------

func _start_bench(state: GameState) -> void:
	for i: int in 5:
		_friend(state, 2 + i, OPEN_SPOT + Vector2i(-8 + 4 * i, 3 - 6 * (i % 2)), BAG[i])
	for i: int in BENCH_ENEMIES:
		_enemy(state, ([&"goblin", &"slime", &"wolf"] as Array[StringName])[i % 3], OPEN_SPOT,
				Vector2((i % 10 - 5) * 40 + 12, (i / 10.0 - 2.0) * 44.0))


## Everybody attacks as often as possible with another weapon each time, and has every buff.
func _bench_frame() -> void:
	var state: GameState = GameServer.state
	_frames += 1
	var fx: WeaponFx = _main.get("weapon_fx") as WeaponFx
	if _frames > 60:
		_costs.append(float(fx.update_usec + FxCanvas.draw_usec) / 1000.0)
	FxCanvas.draw_usec = 0
	if _frames > BENCH_FRAMES:
		_costs.sort()
		var sum: float = 0.0
		for cost: float in _costs:
			sum += cost
		print("weapons_demo bench: WeaponFx update + drawing mean %.2f ms, median %.2f ms, 95%% %.2f ms, worst %.2f ms, %d records now" % [
				sum / _costs.size(), _costs[_costs.size() >> 1], _costs[int(_costs.size() * 0.95)], _costs[-1], fx.active_count()])
		_bench = false
		get_tree().quit()
		return
	for id: int in state.players:
		var player: PlayerState = state.players[id]
		player.stamina = player.max_stamina
		player.hp = player.max_hp
		for buff: StringName in [&"speed", &"strength", &"fire_proof"]:
			player.buffs[buff] = 100
		if id == 3:
			player.buffs[&"giant"] = 100
		if _frames % 24 == id * 4 % 24:
			player.hotbar_index = (floori(_frames / 24.0) + id) % 9
			player.action_cooldown_ticks = 0
			player.inventory.set_slot(player.hotbar_index, ItemStack.new(BAG[player.hotbar_index], 1))
			var cmd: AttackCommand = AttackCommand.new(Vector2.from_angle(float(_frames * id)), 60)
			cmd.player_id = id
			GameServer.submit(cmd)
		if _frames % 45 == id * 5:
			player.skill_slots[0] = ([&"whirlwind", &"meteor_strike", &"shadow_step"] as Array[StringName])[(floori(_frames / 45.0) + id) % 3]
			player.skill_cooldowns.clear()
			var skill: UseSkillCommand = UseSkillCommand.new(0, Vector2.from_angle(float(_frames + id)), 70)
			skill.player_id = id
			GameServer.submit(skill)
	for entity: EntityState in state.entities.values():
		entity.hp = maxi(entity.hp, 1)
