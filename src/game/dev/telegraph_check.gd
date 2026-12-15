extends Node
## Dev run for task 16b, started from the combat sandbox with AI on:
##   tools/godot.sh --path . --max-fps 60 res://src/game/dev/combat_sandbox.tscn -- --ai --telegraphs
## (add `--shots` to save docs/screenshots/task16b_*.png + _3x).
##
## Stages (writing GameServer.state directly, dev only) noon, the player on an open
## area near the spawn (level 10, full stats, hotbar iron sword / 10 walls / hammer),
## keeps EnemyAISystem and removes SpawnSystem (no random spawns), instances main.tscn
## and then plays rounds, the player standing still unless said otherwise:
## 1. a goblin 64 px right: one spear throw (aim line);
## 2. a wolf 30 px right: one bite (arc);
## 3. the forest troll 36 px right: smash (arc), slam (circle, taken standing), smash,
##    then on the second slam the player walks left and tap-dodges left when
##    windup_left <= DODGE_AT_LEFT (out of the circle before the hit: no damage); then
##    its HP is set to 55 % and sword hits follow (boss bar with the damage trail, shot 3
##    ticks after the first hit), its HP is set to 1 and
##    the next hit kills it (big death, boss_defeated shake);
## 4. 23:00, a skeleton 28 px right: one swing at night, then the clock jumps to dawn
##    and it crumbles;
## 5. noon, back on the start tile facing right: wall selected (green ghost), click
##    (placed), click again on the now blocked tile (red ghost: nothing sent), hammer
##    selected (red dashed outline), click (removed).
## Each wind-up logs the tick of enemy_windup, the telegraph start, enemy_attacked, the
## telegraph finish (expected: windup tick + ticks), the progress drawn on the frame
## before the strike, whether the drawn progress ever went back, and player hits.
## HP is refilled (state write) before each round and when it gets low. Exit 0 when every
## telegraph finished on its hit tick, the dodged slam did no damage, the standing slam
## did, and no command was rejected.

const MAIN_SCENE: String = "res://main.tscn"
const SHOT_DIR: String = "res://docs/screenshots/"
const UPSCALE: int = 3
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"sprint_dodge",
		&"attack", &"interact", &"secondary", &"skill_1", &"skill_2"]
const AREA_OFFSET: Vector2i = Vector2i(-8, -5)
const AREA_SIZE: Vector2i = Vector2i(20, 11)
const TIMEOUT_MSEC: int = 240000
const ROUND_TIMEOUT_TICKS: int = 500
## Start walking out of the slam circle (and tap-dodge) at this many ticks left.
const DODGE_AT_LEFT: int = 12
## Screenshots are taken when the telegraph reaches this progress.
const SHOT_PROGRESS: float = 0.6
## Feet centre to troll body centre beyond which the script steps closer to swing.
const SWORD_CLOSE_PX: float = 26.0

enum Phase { SETTLE, GOBLIN, WOLF, TROLL, TROLL_HIT, TROLL_KILL, NIGHT, DAWN, HOME, BUILD, DONE }

var _main: Node = null
var _controller: PlayerController = null
var _combat: CombatViews = null
var _shots: bool = false
var _phase: Phase = Phase.SETTLE
var _phase_ticks: int = 0
var _start: Vector2 = Vector2.ZERO
var _start_tile: Vector2i = Vector2i.ZERO
var _enemy_id: int = 0
var _finished: bool = false
var _start_msec: int = 0
var _path: Array[Vector2i] = []
var _path_index: int = 0
# Per wind-up records: entity, attack, windup tick, ticks, telegraph start tick,
# attacked tick, telegraph finish tick, last progress, went back, hits, extra.
var _records: Array[Dictionary] = []
var _current: Dictionary = {}
var _troll_strikes: int = 0
var _dodge_slam: bool = false
var _dodge_started: bool = false
var _rejections: PackedStringArray = PackedStringArray()
var _failures: PackedStringArray = PackedStringArray()
var _log: PackedStringArray = PackedStringArray()
var _last_drawn: float = -1.0
var _boss_defeated_tick: int = -1
var _boss_bar_seen: bool = false
var _troll_sword_hits: int = 0
var _shot_after_hit_ticks: int = 0
var _crumbled: bool = false
var _placed: int = 0
var _removed: int = 0
var _place_clicks: int = 0
var _build_step: int = 0
var _shots_done: Dictionary[StringName, bool] = {}
var _shot_busy: bool = false


func _ready() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("telegraph_check: no game running")
		return
	_remove_spawning()
	if not _stage(state, state.players[1]):
		push_error("telegraph_check: no open area near the spawn")
		get_tree().quit(1)
		return
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.enemy_windup.connect(_on_enemy_windup)
	GameServer.enemy_attacked.connect(_on_enemy_attacked)
	GameServer.player_hit.connect(_on_player_hit)
	GameServer.enemy_despawned.connect(_on_enemy_despawned)
	GameServer.boss_defeated.connect(_on_boss_defeated)
	GameServer.enemy_hit.connect(func(_p: int, entity_id: int, damage: int, _crit: bool, hp_left: int) -> void:
		if _phase == Phase.TROLL_HIT and entity_id == _enemy_id:
			_troll_sword_hits += 1
			_note("sword hit on the troll: %d, HP left %d (tick %d)" % [damage, hp_left, GameServer.state.tick]))
	GameServer.structure_placed.connect(func(_p: int, tile: Vector2i, id: StringName) -> void:
		_placed += 1
		_note("structure_placed %s on %s (tick %d)" % [id, tile, GameServer.state.tick]))
	GameServer.structure_removed.connect(func(_p: int, tile: Vector2i, id: StringName) -> void:
		_removed += 1
		_note("structure_removed %s on %s (tick %d)" % [id, tile, GameServer.state.tick]))
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	_controller = _main.get("controller") as PlayerController
	_controller.aim_override_enabled = true
	_combat = _main.get("combat_views") as CombatViews
	_combat.telegraphs.started.connect(_on_telegraph_started)
	_combat.telegraphs.finished.connect(_on_telegraph_finished)
	_start_msec = Time.get_ticks_msec()
	print("telegraph_check: start at %s, max_fps %d" % [_start, Engine.max_fps])


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
	_press([])


func _remove_spawning() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	if sim == null:
		return
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.get("class") == &"SpawnSystem":
			sim.remove_system(load(str(entry.get("path"))) as Script)
			print("telegraph_check: removed SpawnSystem (AI kept)")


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
	player.hp = player.max_hp
	player.stamina = player.max_stamina
	player.hunger = 100.0
	player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	player.inventory.set_slot(1, ItemStack.new(&"wall", 10))
	player.inventory.set_slot(2, ItemStack.new(&"hammer", 1))
	player.hotbar_index = 0
	return true


func _player() -> PlayerState:
	return GameServer.state.players[1]


func _enemy() -> EntityState:
	return GameServer.state.entities.get(_enemy_id, null)


func _spawn(def_id: StringName, offset: Vector2) -> void:
	var player: PlayerState = _player()
	player.hp = player.max_hp
	player.stamina = player.max_stamina
	var e: EntityState = Enemies.spawn(GameServer.state, def_id, player.position + offset)
	e.facing = Vector2i.LEFT
	_enemy_id = e.id
	_note("spawned %s #%d at %s (player %s)" % [def_id, e.id, e.position, player.position])


func _despawn() -> void:
	var e: EntityState = _enemy()
	if e != null:
		GameServer.state.entities.erase(e.id)
	_enemy_id = 0


# --- Per tick -----------------------------------------------------------------------

func _on_pre_step() -> void:
	if _finished:
		return
	_phase_ticks += 1
	var player: PlayerState = _player()
	if player.hp < 40 and not player.fainted:
		player.hp = player.max_hp
	if _phase_ticks > ROUND_TIMEOUT_TICKS and _phase != Phase.DONE:
		_fail("round %s timed out" % Phase.keys()[_phase])
		_go(Phase.DONE)
	var e: EntityState = _enemy()
	if e != null:
		_aim_at(Enemies.body_center(e))
	match _phase:
		Phase.SETTLE:
			_press([])
			if _phase_ticks >= 10:
				_spawn(&"goblin", Vector2(64, 0))
				_go(Phase.GOBLIN)
		Phase.GOBLIN:
			_press([])
			if _round_strikes() >= 1 and _phase_ticks_since_strike() >= 25:
				_despawn()
				_spawn(&"wolf", Vector2(30, 0))
				_go(Phase.WOLF)
		Phase.WOLF:
			_press([])
			if _round_strikes() >= 1 and _phase_ticks_since_strike() >= 8:
				_despawn()
				_spawn(&"forest_troll", Vector2(36, 0))
				_troll_strikes = 0
				_go(Phase.TROLL)
		Phase.TROLL:
			_troll_tick(e)
		Phase.TROLL_HIT:
			# Sword hits for the boss bar's damage trail (HP first set to 55 %, dev write,
			# so the bar shows a fight in progress).
			if _phase_ticks == 1 and e != null:
				e.hp = int(float(Enemies.def_of(e).hp) * 0.55)
			_press(_close_in(e, [&"attack"]) if _phase_ticks <= 30 else [])
			if _troll_sword_hits >= 1 and _shot_after_hit_ticks >= 0:
				_shot_after_hit_ticks += 1
				if _shot_after_hit_ticks == 3:
					_boss_bar_seen = _combat.boss_bar.is_shown()
					_note("boss bar: shown %s, hp %d/%d, trail %.1f" % [_boss_bar_seen, _combat.boss_bar.hp,
							_combat.boss_bar.max_hp, _combat.boss_bar.trail_hp])
					_request_shot(&"boss_bar")
			if _phase_ticks >= 36 and e != null:
				e.hp = 1
				_go(Phase.TROLL_KILL)
		Phase.TROLL_KILL:
			_press(_close_in(e, [&"attack"]) if e != null else [])
			if _boss_defeated_tick >= 0 and GameServer.state.tick - _boss_defeated_tick >= 30:
				_press([])
				GameServer.state.clock.tick_in_day = ClockState.ticks_at(23, 0)
				_spawn(&"skeleton", Vector2(28, 0))
				_go(Phase.NIGHT)
		Phase.NIGHT:
			_press([])
			if _round_strikes() >= 1 and _phase_ticks_since_strike() >= 6:
				GameServer.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DAWN_HOUR, 0)
				_note("clock set to 05:00 (dawn)")
				_go(Phase.DAWN)
		Phase.DAWN:
			_press([])
			if _phase_ticks >= 30:
				GameServer.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
				_plan_to(_start_tile)
				_go(Phase.HOME)
		Phase.HOME:
			if _follow():
				_go(Phase.BUILD)
		Phase.BUILD:
			_build_tick()
		_:
			_press([])


func _troll_tick(e: EntityState) -> void:
	if e == null:
		_press([])
		return
	var player: PlayerState = _player()
	var slam_dodge: bool = _dodge_slam and EnemyAI.state_of(e) == EnemyAI.STATE_WINDUP \
			and EnemyAI.attack_id_of(e) == &"slam"
	if slam_dodge and EnemyAI.windup_left_of(e) <= DODGE_AT_LEFT:
		if not _dodge_started:
			_dodge_started = true
			_note("slam dodge: walking + tap-dodging left at windup_left %d (tick %d), distance %.1f px" % [
					EnemyAI.windup_left_of(e), GameServer.state.tick, _distance(e, player)])
		var held: Array = [&"move_left"]
		var since: int = DODGE_AT_LEFT - EnemyAI.windup_left_of(e)
		if since >= 1 and since <= 2:
			held.append(&"sprint_dodge")
		_press(held)
		return
	_press([])
	if _troll_strikes >= 4 and EnemyAI.state_of(e) != EnemyAI.STATE_WINDUP and _phase_ticks_since_strike() >= 8:
		_go(Phase.TROLL_HIT)


## `held` plus a step toward `e` while its body centre is beyond sword reach.
func _close_in(e: EntityState, held: Array) -> Array:
	if e == null:
		return held
	var d: Vector2 = Enemies.body_center(e) - Interaction.feet_center(_player().position)
	if d.length() <= SWORD_CLOSE_PX:
		return held
	var out: Array = held.duplicate()
	if absf(d.x) >= absf(d.y):
		out.append(&"move_right" if d.x > 0.0 else &"move_left")
	else:
		out.append(&"move_down" if d.y > 0.0 else &"move_up")
	return out


func _build_tick() -> void:
	var player: PlayerState = _player()
	_aim_at(Interaction.feet_center(player.position) + Vector2(16, 0))
	match _build_step:
		0:
			# Three steps right: the feet centre crosses into the next tile, so the
			# player's own box does not overlap the tile in front.
			_press([&"move_right"] if _phase_ticks <= 3 else [])
			if _phase_ticks == 3:
				_tap_action(&"hotbar_2")
			if _phase_ticks == 8:
				var preview: BuildPreview = _main.get("build_preview") as BuildPreview
				_note("wall held: ghost on %s mode %s valid %s (%s)" % [_controller.target_tile(), preview.mode,
						preview.ghost.valid, preview.ghost.reason])
				if not preview.ghost_valid():
					_fail("ghost not valid on free grass")
				_request_shot(&"build_ghost")
			if _phase_ticks >= 14:
				_next_build()
		1:
			_press([&"attack"] if _phase_ticks <= 1 else [])
			if _phase_ticks >= 8:
				if _placed != 1:
					_fail("first click placed %d" % _placed)
				_next_build()
		2:
			# The tile is taken now: red ghost, a click must send nothing.
			if _phase_ticks == 2:
				var preview: BuildPreview = _main.get("build_preview") as BuildPreview
				_note("after placing: ghost valid %s (%s)" % [preview.ghost.valid, preview.ghost.reason])
				if preview.ghost.valid:
					_fail("ghost still valid on the wall")
				_request_shot(&"build_ghost_red")
			_press([&"attack"] if _phase_ticks >= 4 and _phase_ticks <= 5 else [])
			if _phase_ticks >= 12:
				if _placed != 1:
					_fail("red ghost click placed again")
				_tap_action(&"hotbar_3")
				_next_build()
		3:
			_press([])
			if _phase_ticks == 6:
				var preview: BuildPreview = _main.get("build_preview") as BuildPreview
				_note("hammer held: mode %s, outline visible %s at %s" % [preview.mode, preview.remove_outline.visible,
						preview.remove_outline.position])
				if preview.mode != BuildPreview.MODE_REMOVE:
					_fail("no removal outline with the hammer")
				_request_shot(&"build_hammer")
			if _phase_ticks >= 12:
				_next_build()
		4:
			_press([&"attack"] if _phase_ticks <= 1 else [])
			if _phase_ticks >= 8:
				if _removed != 1:
					_fail("hammer click removed %d" % _removed)
				_go(Phase.DONE)


func _next_build() -> void:
	_build_step += 1
	_phase_ticks = 0


func _distance(e: EntityState, player: PlayerState) -> float:
	return Enemies.body_center(e).distance_to(Interaction.feet_center(player.position))


func _round_strikes() -> int:
	var n: int = 0
	for r: Dictionary in _records:
		if r["entity"] == _enemy_id and int(r["attacked_tick"]) >= 0:
			n += 1
	return n


func _phase_ticks_since_strike() -> int:
	for i: int in range(_records.size() - 1, -1, -1):
		var r: Dictionary = _records[i]
		if r["entity"] == _enemy_id and int(r["attacked_tick"]) >= 0:
			return GameServer.state.tick - int(r["attacked_tick"])
	return -1


# --- Per frame: drawn progress, screenshots -----------------------------------------

func _process(_delta: float) -> void:
	if _finished:
		return
	if Time.get_ticks_msec() - _start_msec > TIMEOUT_MSEC:
		_fail("timeout in %s" % Phase.keys()[_phase])
		_finish()
		return
	if _phase == Phase.DONE and not _shot_busy:
		_finish()
		return
	if _current.is_empty() or _combat == null:
		return
	var t: Telegraph = _combat.telegraphs.telegraph_of(int(_current["entity"]))
	if t == null or t.struck:
		return
	if t.progress < _last_drawn:
		_current["went_back"] = true
	_last_drawn = t.progress
	if t.progress >= SHOT_PROGRESS:
		var e: EntityState = _enemy()
		var def_id: StringName = e.def_id if e != null else &""
		if def_id == &"goblin":
			_request_shot(&"goblin_aim")
		elif def_id == &"forest_troll" and t.attack_id == &"smash":
			_request_shot(&"troll_smash")
		elif def_id == &"forest_troll" and t.attack_id == &"slam":
			_request_shot(&"troll_slam")
		elif def_id == &"skeleton":
			_request_shot(&"night_telegraph")


func _request_shot(shot: StringName) -> void:
	if not _shots or _shots_done.has(shot) or _shot_busy:
		return
	_shots_done[shot] = true
	_shoot(shot)


func _shoot(shot: StringName) -> void:
	_shot_busy = true
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	var stem: String = SHOT_DIR + "task16b_" + String(shot)
	for pair: Array in [[img, stem + ".png"], [big, stem + "_%dx.png" % UPSCALE]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		if image.save_png(ProjectSettings.globalize_path(path)) != OK:
			_fail("cannot save %s" % path)
	var t: Telegraph = _combat.telegraphs.telegraph_of(_enemy_id) if _combat != null else null
	_note("saved %s (tick %d, telegraph progress %s)" % [stem + ".png", GameServer.state.tick,
			"%.2f" % t.progress if t != null else "-"])
	_shot_busy = false


# --- Events -------------------------------------------------------------------------

func _on_enemy_windup(entity_id: int, attack_id: StringName, ticks: int) -> void:
	var e: EntityState = GameServer.state.entities.get(entity_id, null)
	_current = {
		"entity": entity_id, "def": e.def_id if e != null else &"", "attack": attack_id,
		"windup_tick": GameServer.state.tick, "ticks": ticks, "start_tick": -1, "attacked_tick": -1,
		"finish_tick": -1, "last_progress": -1.0, "went_back": false, "hits": 0, "damage": 0,
		"dodge": false, "distance_at_hit": -1.0, "reach": -1.0, "invulnerable_at_hit": 0,
	}
	if e != null and e.def_id == &"forest_troll" and attack_id == &"slam" and _troll_strikes >= 3:
		_dodge_slam = true
		_current["dodge"] = true
	_last_drawn = -1.0
	_records.append(_current)


func _on_telegraph_started(entity_id: int, _attack_id: StringName, shape: StringName, tick: int) -> void:
	if not _current.is_empty() and _current["entity"] == entity_id:
		_current["start_tick"] = tick
		_current["shape"] = shape


func _on_enemy_attacked(entity_id: int, attack_id: StringName) -> void:
	if _current.is_empty() or _current["entity"] != entity_id:
		return
	_current["attacked_tick"] = GameServer.state.tick
	var e: EntityState = GameServer.state.entities.get(entity_id, null)
	var player: PlayerState = _player()
	if e != null:
		_current["distance_at_hit"] = _distance(e, player)
		var attack: Dictionary = Telegraph.attack_of(Enemies.def_of(e), attack_id)
		_current["reach"] = EnemyDef.attack_range(attack) + Combat.PLAYER_BODY_RADIUS_PX
		_current["invulnerable_at_hit"] = player.invulnerable_ticks
	if e != null and e.def_id == &"forest_troll":
		_troll_strikes += 1


func _on_telegraph_finished(entity_id: int, _attack_id: StringName, tick: int, last_progress: float) -> void:
	if not _current.is_empty() and _current["entity"] == entity_id:
		_current["finish_tick"] = tick
		_current["last_progress"] = last_progress
		if _current["dodge"]:
			_dodge_slam = false
			_dodge_started = false


func _on_player_hit(player_id: int, damage: int, _hp_left: int, _source: Vector2, _blocked: bool) -> void:
	if player_id != 1 or _current.is_empty():
		return
	# Melee hits arrive in the strike step; spear hits later (same record).
	_current["hits"] = int(_current["hits"]) + 1
	_current["damage"] = int(_current["damage"]) + damage
	_current["hit_tick"] = GameServer.state.tick


func _on_enemy_despawned(entity_id: int, reason: String) -> void:
	var view: EnemyView = null
	if _combat != null:
		view = _combat.enemies.view_of(entity_id)
	_note("enemy_despawned #%d %s (tick %d)" % [entity_id, reason, GameServer.state.tick])
	if reason == "dawn":
		# EnemiesView handled the signal first (connected earlier) or will right after.
		call_deferred(&"_check_crumble", entity_id, view)
		_request_shot(&"crumble")


func _check_crumble(entity_id: int, view: EnemyView) -> void:
	_crumbled = view != null and is_instance_valid(view) and view.is_crumbling()
	_note("skeleton #%d crumbling: %s" % [entity_id, _crumbled])
	if entity_id == _enemy_id:
		_enemy_id = 0


func _on_boss_defeated(def_id: StringName) -> void:
	_boss_defeated_tick = GameServer.state.tick
	_note("boss_defeated %s (tick %d)" % [def_id, _boss_defeated_tick])
	_enemy_id = 0
	call_deferred(&"_check_shake")


func _check_shake() -> void:
	_note("after boss_defeated: screen shake active %s" % (_combat.shake.is_active() if _combat != null else false))


func _on_command_rejected(player_id: int, command: StringName, reason: String) -> void:
	_rejections.append("tick %d player %d %s: %s (%s)" % [GameServer.state.tick, player_id, command, reason,
			Phase.keys()[_phase]])


# --- Helpers ------------------------------------------------------------------------

func _go(phase: Phase) -> void:
	_phase = phase
	_phase_ticks = 0


func _note(line: String) -> void:
	_log.append(line)
	print("telegraph_check: " + line)


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("telegraph_check: FAIL %s" % message)


func _aim_at(world: Vector2) -> void:
	_controller.aim_override = world


func _press(held: Array) -> void:
	for action: StringName in ACTIONS:
		if held.has(action):
			Input.action_press(action)
		else:
			Input.action_release(action)


func _tap_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventAction = InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _plan_to(goal: Vector2i) -> void:
	_path = DevPaths.plan(GameServer.state, WorldMap.world_to_tile(Interaction.feet_center(_player().position)),
			func(tile: Vector2i) -> bool: return tile == goal)
	_path_index = 0


func _follow() -> bool:
	var steer: Array = DevPaths.steer(_path, _path_index, _player().position)
	var action: StringName = steer[0]
	_path_index = steer[1]
	_press([] if action == &"" else [action])
	return action == &""


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_press([])
	print("telegraph_check: ---- tick log ----")
	var standing_slam_hit: bool = false
	var dodged_slam_clean: bool = false
	for r: Dictionary in _records:
		var expected: int = Telegraph.hit_tick(int(r["windup_tick"]), int(r["ticks"]))
		print(("telegraph_check: %s #%d %s (%s, %d ticks): windup tick %d, telegraph start %d | attacked tick %d, " +
				"telegraph finish %d, expected %d | last drawn progress %.3f, went back %s | player hits %d (dmg %d), " +
				"distance at hit %.1f / reach %.1f, invulnerable %d%s") % [r["def"], r["entity"], r["attack"],
				r.get("shape", "?"), r["ticks"], r["windup_tick"], r["start_tick"], r["attacked_tick"], r["finish_tick"],
				expected, r["last_progress"], r["went_back"], r["hits"], r["damage"], r["distance_at_hit"], r["reach"],
				r["invulnerable_at_hit"], " [DODGE]" if r["dodge"] else ""])
		if int(r["attacked_tick"]) < 0:
			continue
		if int(r["start_tick"]) != int(r["windup_tick"]):
			_fail("%s %s telegraph started at %d, windup at %d" % [r["def"], r["attack"], r["start_tick"], r["windup_tick"]])
		if int(r["attacked_tick"]) != expected or int(r["finish_tick"]) != expected:
			_fail("%s %s finished at %d (attacked %d), expected %d" % [r["def"], r["attack"], r["finish_tick"],
					r["attacked_tick"], expected])
		if r["went_back"]:
			_fail("%s %s drawn progress went back" % [r["def"], r["attack"]])
		if r["attack"] == &"slam":
			var melee_hit: bool = int(r["hits"]) > 0 and int(r.get("hit_tick", -1)) == int(r["attacked_tick"])
			if r["dodge"]:
				dodged_slam_clean = not melee_hit and float(r["distance_at_hit"]) > float(r["reach"])
			elif melee_hit:
				standing_slam_hit = true
	print("telegraph_check: ---- notes ----")
	print("telegraph_check: boss bar shown while engaged/damaged: %s; boss defeated tick %d; skeleton crumbled %s" % [
			_boss_bar_seen, _boss_defeated_tick, _crumbled])
	print("telegraph_check: placed %d, removed %d, command_rejected %d" % [_placed, _removed, _rejections.size()])
	for line: String in _rejections.slice(0, 10):
		print("  rejected " + line)
	if not standing_slam_hit:
		_fail("the standing slam did not hit")
	if not dodged_slam_clean:
		_fail("the dodged slam hit or the player was still inside the circle")
	if not _boss_bar_seen:
		_fail("boss bar not shown")
	if _boss_defeated_tick < 0:
		_fail("boss not defeated")
	if not _crumbled:
		_fail("skeleton did not crumble")
	if not _rejections.is_empty():
		_fail("rejections")
	print("telegraph_check: %s" % ("PASS" if _failures.is_empty() else "FAIL: " + "; ".join(_failures)))
	get_tree().quit(0 if _failures.is_empty() else 1)
