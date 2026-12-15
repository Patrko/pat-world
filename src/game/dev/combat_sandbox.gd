extends Node
## Dev scene (task 16a): combat sandbox in the real game scene. Run windowed:
##   tools/godot.sh --path . res://src/game/dev/combat_sandbox.tscn                 (play)
##   tools/godot.sh --path . --max-fps 60 res://src/game/dev/combat_sandbox.tscn -- --check
##   tools/godot.sh --path . --disable-vsync --max-fps 144 res://src/game/dev/combat_sandbox.tscn -- --check
##   tools/godot.sh --path . --max-fps 60 res://src/game/dev/combat_sandbox.tscn -- --shots
## `--ai` keeps the enemy AI and spawning (by default they are switched off, so the
## enemies stand still). `--ai --telegraphs` runs the task 16b check instead
## (src/game/dev/telegraph_check.gd: its own staging, AI on, spawning off).
##
## Before it instances main.tscn it stages the situation by writing GameServer.state
## directly (dev only: views never do this): noon; the player on a free tile of an open
## area near the spawn, facing right, level 10, Agility 30 (crits show), full stats,
## hotbar iron sword / bow / 40 arrows, an iron shield in the equipment shield slot,
## skills Q = power strike, R = lunge; enemies standing around it: a forest troll
## right (in sword reach), a slime above, a wolf left, a skeleton below, a goblin far
## right (bow target, and the owner of the dev spear throws). With the AI off it removes
## EnemyAISystem and SpawnSystem from the running Simulation (looked up by class name,
## skipped if missing).
##
## --check / --shots drive the game only through input (Input.action_press on
## GameServer.pre_step, before the controller reads it; hotbar keys as parsed input
## events) and the controller's aim_override, plus DevThrowCommand for enemy hits and
## AssignSkillCommand: hold attack on the troll (stepping after it), walk back, kill the slime, power strike the wolf,
## lunge right, assign spin slash / second wind and spin, bow two arrows at the goblin,
## back to the sword, walk home, sprint (hold Shift), rest for stamina, four tap-dodges,
## block-walk, a spear hit while walking (knockback), a blocked spear hit, second wind
## (spears thrown from close by, owned by the goblin). It counts
## position_corrected, command_rejected and prediction mismatches (the controller's
## predicted position differing from the authoritative one at a pre_step), checks that
## taps never sprint, that a hold starts sprinting on the 5th tick, that block-walking
## moves 1.6 px per tick, and that the hits knocked the player back. Exit 0 when all pass.
## --shots also saves docs/screenshots/task16a_{swing,hit,bow,dodge}.png (+ _3x).

const MAIN_SCENE: String = "res://main.tscn"
const SHOT_DIR: String = "res://docs/screenshots/"
const UPSCALE: int = 3
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"sprint_dodge",
		&"attack", &"interact", &"secondary", &"skill_1", &"skill_2"]
## Open area around the start tile: offset of its top-left and size, in tiles.
const AREA_OFFSET: Vector2i = Vector2i(-6, -5)
const AREA_SIZE: Vector2i = Vector2i(20, 11)
## Enemies: def id, feet offset from the player's start feet (px).
const ENEMIES: Array[Array] = [
	[&"forest_troll", Vector2(26, 0)], [&"slime", Vector2(0, -24)], [&"wolf", Vector2(-24, 0)],
	[&"skeleton", Vector2(0, 34)], [&"goblin", Vector2(120, -10)],
]
const TIMEOUT_MSEC: int = 150000
## Feet centre to troll body centre beyond which the script steps closer (reach 20 + body 12).
const TROLL_REACH_PX: float = 28.0
## Dev spear throws start this far right of the player, aimed where it will be.
const THROW_DISTANCE_PX: float = 32.0

enum Phase { SETTLE, TROLL, HOME, SLIME, POWER, LUNGE, ASSIGN, SPIN, SELECT_BOW, BOW, SELECT_SWORD, RETURN, SPRINT,
		REST, DODGE_LEFT, DODGE_UP, DODGE_DOWN, DODGE_RIGHT, BLOCK_WALK, KNOCK, KNOCK_BLOCKED, HEAL, END, DONE }

var _main: Node = null
var _controller: PlayerController = null
var _scripted: bool = false
var _shots: bool = false
var _phase: Phase = Phase.SETTLE
var _phase_ticks: int = 0
var _start: Vector2 = Vector2.ZERO
var _start_tile: Vector2i = Vector2i.ZERO
var _ids: Dictionary[StringName, int] = {}
var _path: Array[Vector2i] = []
var _path_index: int = 0
var _finished: bool = false
var _start_msec: int = 0
var _frames: int = 0
var _frame_time: float = 0.0
# Counters.
var _corrections: PackedStringArray = PackedStringArray()
var _rejections: PackedStringArray = PackedStringArray()
var _mismatches: PackedStringArray = PackedStringArray()
var _failures: PackedStringArray = PackedStringArray()
var _troll_hits: int = 0
var _swings: int = 0
var _kills: int = 0
var _killed: PackedStringArray = PackedStringArray()
var _xp: int = 0
var _skills: PackedStringArray = PackedStringArray()
var _arrows: int = 0
var _dodges: int = 0
var _hits: int = 0
var _blocked_hits: int = 0
var _forced_ticks_seen: int = 0
var _tap_sprint_ticks: int = 0
var _first_sprint_tick: int = -1
var _block_steps: PackedFloat32Array = PackedFloat32Array()
var _last_pos: Vector2 = Vector2.ZERO
# Screenshots.
var _shot_pending: StringName = &""
var _shots_done: Dictionary[StringName, bool] = {}
var _shot_wait_frames: int = 0


const TELEGRAPH_CHECK: String = "res://src/game/dev/telegraph_check.gd"


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--telegraphs"):
		var check: Node = Node.new()
		check.name = "TelegraphCheck"
		check.set_script(load(TELEGRAPH_CHECK))
		add_child(check)
		return
	_shots = args.has("--shots")
	_scripted = _shots or args.has("--check")
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("combat_sandbox: no game running")
		return
	if not args.has("--ai"):
		_disable_ai()
	if not _stage(state, state.players[1]):
		push_error("combat_sandbox: no open area near the spawn")
		get_tree().quit(1)
		return
	# Connected before the game scene exists: input is set before the controller reads it.
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.position_corrected.connect(_on_position_corrected)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.enemy_hit.connect(_on_enemy_hit)
	GameServer.enemy_killed.connect(_on_enemy_killed)
	GameServer.xp_gained.connect(_on_xp_gained)
	GameServer.attack_swung.connect(_on_attack_swung)
	GameServer.skill_used.connect(_on_skill_used)
	GameServer.dodged.connect(_on_dodged)
	GameServer.player_hit.connect(_on_player_hit)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	_controller = _main.get("controller") as PlayerController
	_start_msec = Time.get_ticks_msec()
	if _scripted:
		_controller.aim_override_enabled = true
		print("combat_sandbox: scripted run at %s; max_fps %d, vsync %d" % [_start, Engine.max_fps,
				DisplayServer.window_get_vsync_mode()])


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
	if _scripted:
		_press([])


## Removes the AI and spawn systems from the running simulation (dev only).
func _disable_ai() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	if sim == null or not sim.has_method(&"remove_system"):
		return
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.get("class") in [&"EnemyAISystem", &"SpawnSystem"]:
			var script: Script = load(str(entry.get("path"))) as Script
			if script != null:
				sim.remove_system(script)
				print("combat_sandbox: removed %s" % entry.get("class"))


func _stage(state: GameState, player: PlayerState) -> bool:
	var origin: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
	var path: Array[Vector2i] = DevPaths.plan(state, origin,
			func(tile: Vector2i) -> bool: return DevPaths.is_open_area(state, tile + AREA_OFFSET, AREA_SIZE))
	if path.is_empty():
		return false
	_start_tile = path[path.size() - 1]
	_start = DevPaths.stand_position(_start_tile)
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	player.position = _start
	player.facing = Vector2i.RIGHT
	player.level = 10
	player.stats[&"agi"] = 30
	player.hp = player.max_hp
	player.stamina = player.max_stamina
	player.hunger = 100.0
	player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	player.inventory.set_slot(1, ItemStack.new(&"bow", 1))
	player.inventory.set_slot(2, ItemStack.new(&"arrow", 40))
	player.hotbar_index = 0
	player.equipment[&"shield"] = &"iron_shield"
	player.skill_slots[0] = &"power_strike"
	player.skill_slots[1] = &"lunge"
	for entry: Array in ENEMIES:
		var def_id: StringName = entry[0]
		var offset: Vector2 = entry[1]
		var enemy: EntityState = Enemies.spawn(state, def_id, _start + offset)
		if enemy != null:
			enemy.facing = Vector2i.LEFT if offset.x > 0.0 else Vector2i.RIGHT
			_ids[def_id] = enemy.id
	return true


func _player() -> PlayerState:
	return GameServer.state.players[1]


func _enemy_center(def_id: StringName) -> Vector2:
	var entity: EntityState = GameServer.state.entities.get(_ids.get(def_id, -1), null)
	return Enemies.body_center(entity) if entity != null else _start


func _process(delta: float) -> void:
	if _finished or not _scripted:
		return
	_frames += 1
	_frame_time += delta
	if Time.get_ticks_msec() - _start_msec > TIMEOUT_MSEC:
		_fail("timeout in phase %s" % Phase.keys()[_phase])
		_finish()
		return
	if _shot_pending != &"":
		_shot_wait_frames -= 1
		if _shot_wait_frames <= 0:
			var shot: StringName = _shot_pending
			_shot_pending = &""
			_shoot(shot)
	if _phase == Phase.DONE:
		_finish()


## Requests screenshot `name` `frames` frames from now (once per name, --shots only).
func _request_shot(shot: StringName, frames: int) -> void:
	if not _shots or _shots_done.has(shot) or _shot_pending != &"":
		return
	_shots_done[shot] = true
	_shot_pending = shot
	_shot_wait_frames = frames


func _on_pre_step() -> void:
	if not _scripted or _finished:
		return
	var player: PlayerState = _player()
	if _controller.predicted != player.position:
		_mismatches.append("tick %d %s: predicted %s, state %s" % [GameServer.state.tick, Phase.keys()[_phase],
				_controller.predicted, player.position])
	if player.forced_ticks_left > 0:
		_forced_ticks_seen += 1
	_phase_ticks += 1
	match _phase:
		Phase.SETTLE:
			_press([])
			_aim_at(_enemy_center(&"forest_troll"))
			if _phase_ticks >= 10:
				_go(Phase.TROLL)
		Phase.TROLL:
			# Knockback pushes the troll away: step after it to stay in sword reach.
			var troll: Vector2 = _enemy_center(&"forest_troll")
			_aim_at(troll)
			var far: bool = Interaction.feet_center(player.position).distance_to(troll) > TROLL_REACH_PX
			_press([&"attack", &"move_right"] if far else [&"attack"])
			if _troll_hits >= 5 or _phase_ticks > 80:
				_press([])
				_plan_to(_start_tile)
				_go(Phase.HOME)
		Phase.HOME:
			if _follow():
				_go(Phase.SLIME)
		Phase.SLIME:
			_aim_at(_enemy_center(&"slime"))
			_press([&"attack"] if _phase_ticks <= 2 else [])
			if _phase_ticks >= 20:
				_go(Phase.POWER)
		Phase.POWER:
			_aim_at(_enemy_center(&"wolf"))
			_press([&"skill_1"] if _phase_ticks <= 2 else [])
			if _phase_ticks >= 15:
				_go(Phase.LUNGE)
		Phase.LUNGE:
			_aim_at(_player().position + Vector2(40, -3))
			_press([&"skill_2"] if _phase_ticks <= 2 else [])
			if _phase_ticks >= 15:
				_go(Phase.ASSIGN)
		Phase.ASSIGN:
			if _phase_ticks == 1:
				for pair: Array in [[0, &"spin_slash"], [1, &"second_wind"]]:
					var cmd: AssignSkillCommand = AssignSkillCommand.new(pair[0], pair[1])
					cmd.player_id = 1
					GameServer.submit(cmd)
			if _phase_ticks >= 3:
				_go(Phase.SPIN)
		Phase.SPIN:
			_press([&"skill_1"] if _phase_ticks <= 2 else [])
			if _phase_ticks >= 12:
				_go(Phase.SELECT_BOW)
		Phase.SELECT_BOW:
			if _phase_ticks == 1:
				_tap_action(&"hotbar_2")
			if _phase_ticks >= 4:
				_go(Phase.BOW)
		Phase.BOW:
			_aim_at(_enemy_center(&"goblin"))
			var fire: bool = (_phase_ticks >= 1 and _phase_ticks <= 2) or (_phase_ticks >= 20 and _phase_ticks <= 21)
			_press([&"attack"] if fire else [])
			if _phase_ticks >= 45:
				_go(Phase.SELECT_SWORD)
		Phase.SELECT_SWORD:
			if _phase_ticks == 1:
				_tap_action(&"hotbar_1")
			if _phase_ticks >= 4:
				_plan_to(_start_tile + Vector2i(-4, 0))
				_go(Phase.RETURN)
		Phase.RETURN:
			if _follow():
				_last_pos = _player().position
				_go(Phase.SPRINT)
		Phase.SPRINT:
			if _phase_ticks > 1 and _player().is_sprinting and _first_sprint_tick < 0:
				# The state after the previous step: the tick index of that step.
				_first_sprint_tick = _phase_ticks - 1
			_press([&"move_right", &"sprint_dodge"] if _phase_ticks <= 20 else [])
			if _phase_ticks >= 26:
				_go(Phase.REST)
		Phase.REST:
			# Stamina for four dodges (20 each).
			_press([])
			if player.stamina >= player.max_stamina - 1.0 or _phase_ticks > 400:
				_go(Phase.DODGE_LEFT)
		Phase.DODGE_LEFT:
			_dodge_phase(&"move_left", Phase.DODGE_UP)
		Phase.DODGE_UP:
			_dodge_phase(&"move_up", Phase.DODGE_DOWN)
		Phase.DODGE_DOWN:
			_dodge_phase(&"move_down", Phase.DODGE_RIGHT)
		Phase.DODGE_RIGHT:
			_dodge_phase(&"move_right", Phase.BLOCK_WALK)
		Phase.BLOCK_WALK:
			if _phase_ticks > 3 and _phase_ticks <= 18:
				_block_steps.append(player.position.distance_to(_last_pos))
				if not Combat.is_blocking(player):
					_fail("not blocking while block-walking (tick %d)" % _phase_ticks)
			_last_pos = player.position
			_press([&"secondary", &"move_left"] if _phase_ticks <= 18 else [])
			if _phase_ticks >= 22:
				_go(Phase.KNOCK)
		Phase.KNOCK:
			_press([&"move_up"] if _phase_ticks <= 14 else [])
			if _phase_ticks == 4:
				_throw(Vector2(0, -MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)))
			if _phase_ticks >= 25:
				_go(Phase.KNOCK_BLOCKED)
		Phase.KNOCK_BLOCKED:
			# Face the goblin (right), raise the shield, then take the throw.
			if _phase_ticks <= 1:
				_press([&"move_right"])
			else:
				_press([&"secondary"] if _phase_ticks <= 20 else [])
			if _phase_ticks == 6:
				_throw(Vector2.ZERO)
			if _phase_ticks >= 26:
				_go(Phase.HEAL)
		Phase.HEAL:
			_press([&"skill_2"] if _phase_ticks <= 2 else [])
			if _phase_ticks >= 10:
				_go(Phase.END)
		Phase.END:
			_press([])
			if _phase_ticks >= 20:
				_go(Phase.DONE)
		_:
			_press([])


## Walk along `move` 4 ticks, tap Shift (held 2 ticks), keep walking until the dash is
## over, stand 6 ticks. Taps must never sprint.
func _dodge_phase(move: StringName, next: Phase) -> void:
	if _player().is_sprinting:
		_tap_sprint_ticks += 1
	if _phase_ticks <= 4:
		_press([move])
	elif _phase_ticks <= 6:
		_press([move, &"sprint_dodge"])
	elif _phase_ticks <= 12:
		_press([move])
	else:
		_press([])
	if _phase_ticks >= 18:
		_go(next)


## A dev spear (owner: the goblin) from THROW_DISTANCE_PX right of the player, aimed
## where its body centre will be when the spear arrives if it keeps moving by
## `step_per_tick` (this tick's move included).
func _throw(step_per_tick: Vector2) -> void:
	var center: Vector2 = Interaction.feet_center(_player().position)
	var from: Vector2 = center + Vector2(THROW_DISTANCE_PX, 0)
	var per_tick: float = Combat.PROJECTILE_SPEED_PX / float(ClockState.TICKS_PER_SECOND)
	var target: Vector2 = center + step_per_tick * (1.0 + THROW_DISTANCE_PX / per_tick)
	var cmd: DevThrowCommand = DevThrowCommand.new(from, target, _ids.get(&"goblin", 0), 12)
	GameServer.submit(cmd)


func _aim_at(world: Vector2) -> void:
	_controller.aim_override = world


func _tile_of(feet: Vector2) -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(feet))


func _plan_to(goal: Vector2i) -> void:
	_path = DevPaths.plan(GameServer.state, _tile_of(_player().position),
			func(tile: Vector2i) -> bool: return tile == goal)
	_path_index = 0


func _follow() -> bool:
	if _phase_ticks > _path.size() * 20 + 100:
		_fail("stuck returning at %s" % _player().position)
		_go(Phase.DONE)
		return false
	var steer: Array = DevPaths.steer(_path, _path_index, _player().position)
	var action: StringName = steer[0]
	_path_index = steer[1]
	_press([] if action == &"" else [action])
	return action == &""


func _go(phase: Phase) -> void:
	_phase = phase
	_phase_ticks = 0


func _press(held: Array) -> void:
	for action: StringName in ACTIONS:
		if held.has(action):
			Input.action_press(action)
		else:
			Input.action_release(action)


## A press and release of `action` as input events (reaches _unhandled_input).
func _tap_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventAction = InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _shoot(shot: StringName) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	var stem: String = SHOT_DIR + "task16a_" + String(shot)
	for pair: Array in [[img, stem + ".png"], [big, stem + "_%dx.png" % UPSCALE]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		if image.save_png(ProjectSettings.globalize_path(path)) != OK:
			_fail("cannot save %s" % path)
		else:
			print("combat_sandbox: saved %s (phase %s, tick %d)" % [path, Phase.keys()[_phase], GameServer.state.tick])


func _on_position_corrected(player_id: int, position: Vector2) -> void:
	_corrections.append("tick %d player %d -> %s (%s)" % [GameServer.state.tick, player_id, position,
			Phase.keys()[_phase]])


func _on_command_rejected(player_id: int, command: StringName, reason: String) -> void:
	_rejections.append("tick %d player %d %s: %s (%s)" % [GameServer.state.tick, player_id, command, reason,
			Phase.keys()[_phase]])


func _on_attack_swung(player_id: int, _aim: Vector2, _item: StringName, ranged: bool) -> void:
	if player_id != 1:
		return
	if ranged:
		_arrows += 1
		if _arrows == 1:
			_request_shot(&"bow", 6)
	else:
		_swings += 1
		if _swings == 1:
			_request_shot(&"swing", 4)


func _on_enemy_hit(_player_id: int, entity_id: int, _damage: int, _crit: bool, _hp_left: int) -> void:
	if entity_id == _ids.get(&"forest_troll", -1):
		_troll_hits += 1
		if _troll_hits == 4:
			_request_shot(&"hit", 5)


func _on_enemy_killed(_entity_id: int, def_id: StringName, _killer: int, _xp_amount: int, _position: Vector2) -> void:
	_kills += 1
	_killed.append("%s@%s" % [def_id, Phase.keys()[_phase]])


func _on_xp_gained(_player_id: int, amount: int, _source: String) -> void:
	_xp += amount


func _on_skill_used(_player_id: int, skill_id: StringName, _slot: int, _aim: Vector2) -> void:
	_skills.append(String(skill_id))


func _on_dodged(_player_id: int, _direction: Vector2) -> void:
	_dodges += 1
	if _dodges == 1:
		_request_shot(&"dodge", 6)


func _on_player_hit(_player_id: int, _damage: int, _hp_left: int, _source: Vector2, blocked: bool) -> void:
	_hits += 1
	if blocked:
		_blocked_hits += 1


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("combat_sandbox: FAIL %s" % message)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_press([])
	var fps: float = float(_frames) / _frame_time if _frame_time > 0.0 else 0.0
	var max_block_step: float = 0.0
	for s: float in _block_steps:
		max_block_step = maxf(max_block_step, s)
	print("combat_sandbox: ---- report ----")
	print("combat_sandbox: %.1f FPS over %d frames, %d ticks" % [fps, _frames, GameServer.state.tick])
	print("combat_sandbox: swings %d (troll hits %d), arrows %d, skills %s, kills %d, xp %d" % [
			_swings, _troll_hits, _arrows, ",".join(_skills), _kills, _xp])
	var combat: CombatViews = _main.get("combat_views") as CombatViews
	print("combat_sandbox: killed %s; enemy views %d, living enemies %d" % [", ".join(_killed),
			combat.enemies.count() if combat != null else -1, EnemiesView.enemy_ids(GameServer.state).size()])
	print("combat_sandbox: dodges %d, ticks sprinting during taps %d, hold sprinted from tick %d (expected %d)" % [
			_dodges, _tap_sprint_ticks, _first_sprint_tick, SprintDodgeInput.TAP_TICKS + 1])
	print("combat_sandbox: block-walk steps %d, longest %.3f px (block speed %.2f px/tick)" % [_block_steps.size(),
			max_block_step, MoveCommand.speed(false, true) / float(ClockState.TICKS_PER_SECOND)])
	print("combat_sandbox: player hits %d (blocked %d), ticks of forced motion seen %d" % [_hits, _blocked_hits,
			_forced_ticks_seen])
	print("combat_sandbox: position_corrected %d, command_rejected %d, prediction mismatches %d" % [
			_corrections.size(), _rejections.size(), _mismatches.size()])
	for line: String in _corrections.slice(0, 10):
		print("  correction " + line)
	for line: String in _rejections.slice(0, 10):
		print("  rejected " + line)
	for line: String in _mismatches.slice(0, 10):
		print("  mismatch " + line)
	if not _corrections.is_empty() or not _rejections.is_empty() or not _mismatches.is_empty():
		_fail("corrections, rejections or mismatches")
	if _troll_hits < 5:
		_fail("only %d troll hits" % _troll_hits)
	if _arrows < 2:
		_fail("only %d arrows" % _arrows)
	if _skills.size() < 4:
		_fail("only %d skills used" % _skills.size())
	if _dodges < 4:
		_fail("only %d dodges" % _dodges)
	if _tap_sprint_ticks > 0:
		_fail("taps sprinted")
	if _first_sprint_tick != SprintDodgeInput.TAP_TICKS + 1:
		_fail("hold sprinted from tick %d" % _first_sprint_tick)
	if _block_steps.is_empty() or max_block_step > MoveCommand.speed(false, true) / 20.0 + 0.001:
		_fail("block-walk too fast or not measured")
	if _hits < 2 or _blocked_hits < 1:
		_fail("expected 2 player hits, 1 blocked")
	if _kills < 1:
		_fail("no kill")
	print("combat_sandbox: %s" % ("PASS" if _failures.is_empty() else "FAIL: " + "; ".join(_failures)))
	get_tree().quit(0 if _failures.is_empty() else 1)
