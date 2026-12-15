extends TestCase
## Task 16b views, without rendering: telegraph progress math and timing against the
## simulation, telegraph shape per attack, the telegraph lifecycle, the boss bar
## visibility rule, and the placement ghost / hammer outline gating of the click.


# --- Telegraph progress ---

func test_progress_math() -> void:
	assert_eq(Telegraph.progress_at(24, 24, 0.0), 0.0, "starts empty")
	assert_almost_eq(Telegraph.progress_at(24, 12, 0.5), 12.5 / 24.0, 0.0001, "ticks done + fraction")
	assert_eq(Telegraph.progress_at(24, 1, 1.0), 1.0, "full on the frame the strike step runs")
	assert_eq(Telegraph.progress_at(24, 0, 0.3), 1.0, "clamped")
	assert_eq(Telegraph.progress_at(0, 0, 0.0), 1.0, "no wind-up")
	assert_eq(Telegraph.progress_at(36, 36, 2.0), 1.0 / 36.0, "fraction clamped to 1")
	assert_eq(Telegraph.hit_tick(100, 24), 124)
	assert_eq(Telegraph.hit_tick(100, -3), 100)


## The fill reaches the outline exactly on the step whose events carry the hit.
func _check_timing(def_id: StringName, attack_index: int, offset: Vector2) -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var e: EntityState = f.enemy(def_id, f.center() + offset)
	f.engage(e, attack_index)
	var events: Array[GameEvent] = f.steps_until(&"enemy_windup", 20)
	var windups: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_windup")
	if not assert_eq(windups.size(), 1, "%s winds up" % def_id):
		return
	var ticks: int = int(windups[0].data["ticks"])
	var start: int = f.state.tick
	assert_eq(Telegraph.progress_at(ticks, EnemyAI.windup_left_of(e), 0.0), 0.0, "%s: empty at the event" % def_id)
	var last: float = 0.0
	for i: int in ticks + 2:
		var left: int = EnemyAI.windup_left_of(e)
		var before_step: float = Telegraph.progress_at(ticks, left, 0.999999)
		assert_true(before_step >= last, "%s: progress never goes back" % def_id)
		last = before_step
		events = f.step()
		if not CombatFixture.of_type(events, &"enemy_attacked").is_empty():
			assert_eq(f.state.tick, Telegraph.hit_tick(start, ticks), "%s: hit on hit_tick" % def_id)
			assert_almost_eq(before_step, 1.0, 0.0001, "%s: full just before the hit step" % def_id)
			assert_true(EnemyAI.state_of(e) != EnemyAI.STATE_WINDUP, "%s: left the wind-up" % def_id)
			return
		assert_true(Telegraph.progress_at(ticks, EnemyAI.windup_left_of(e), 0.0) < 1.0, "%s: not full early" % def_id)
	assert_true(false, "%s never struck" % def_id)


func test_telegraph_completes_on_the_hit_tick() -> void:
	_check_timing(&"forest_troll", 0, Vector2(20, 0))
	_check_timing(&"forest_troll", 1, Vector2(20, 0))
	_check_timing(&"wolf", 0, Vector2(12, 0))
	_check_timing(&"goblin", 0, Vector2(70, 0))


# --- Shapes ---

func test_shape_per_attack() -> void:
	var troll: EnemyDef = ContentDB.enemy(&"forest_troll")
	assert_eq(Telegraph.shape_for(Telegraph.attack_of(troll, &"smash")), Telegraph.SHAPE_ARC, "troll smash: arc")
	assert_eq(Telegraph.shape_for(Telegraph.attack_of(troll, &"slam")), Telegraph.SHAPE_CIRCLE, "troll slam: circle")
	var goblin: EnemyDef = ContentDB.enemy(&"goblin")
	assert_eq(Telegraph.shape_for(goblin.attacks[0]), Telegraph.SHAPE_AIM, "goblin throw: aim line")
	var wolf: EnemyDef = ContentDB.enemy(&"wolf")
	assert_eq(Telegraph.shape_for(wolf.attacks[0]), Telegraph.SHAPE_ARC, "wolf bite: arc")
	assert_eq(Telegraph.attack_of(troll, &"nope"), {}, "unknown attack")


func test_telegraph_lifecycle() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var troll: EntityState = f.enemy(&"forest_troll", f.center() + Vector2(20, 0))
	f.engage(troll, 1)
	f.steps_until(&"enemy_windup", 20)
	var telegraphs: Telegraphs = Telegraphs.new()
	var got: Array = []
	telegraphs.started.connect(func(id: int, attack: StringName, shape: StringName, tick: int) -> void:
		got.append(["started", id, attack, shape, tick]))
	telegraphs.finished.connect(func(id: int, attack: StringName, tick: int, last: float) -> void:
		got.append(["finished", id, attack, tick, last]))
	var t: Telegraph = telegraphs.start(f.state, troll.id, &"slam", 36)
	if not assert_not_null(t):
		telegraphs.free()
		return
	assert_eq(t.shape, Telegraph.SHAPE_CIRCLE)
	assert_eq(t.range_px, 40.0)
	assert_eq(t.position, InterpolatedBody.pixel_round(Enemies.body_center(troll)), "at the body centre")
	var start: int = f.state.tick
	f.steps(10)
	telegraphs.update(f.state, 0.5, 0.016)
	assert_almost_eq(t.progress, 10.5 / 36.0, 0.0001)
	f.steps_until(&"enemy_attacked", 40)
	telegraphs.update(f.state, 0.0, 0.016)
	assert_true(t.struck, "struck when the state left the wind-up")
	assert_eq(got.size(), 2)
	assert_eq(got[0], ["started", troll.id, &"slam", Telegraph.SHAPE_CIRCLE, start])
	assert_eq(got[1][3], Telegraph.hit_tick(start, 36), "finished on the hit tick")
	telegraphs.update(f.state, 0.0, Telegraph.IMPACT_SECONDS + 0.01)
	assert_eq(telegraphs.count(), 0, "gone after the impact flash")
	# A killed enemy's telegraph goes at once.
	f.steps(200)
	var t2: Telegraph = telegraphs.start(f.state, troll.id, &"smash", 24)
	if t2 != null:
		f.state.entities.erase(troll.id)
		telegraphs.update(f.state, 0.0, 0.016)
		assert_eq(telegraphs.count(), 0)
	telegraphs.free()


func test_pixel_line_is_connected() -> void:
	var cells: Array[Vector2i] = Telegraph.pixel_line(Vector2i(0, 0), Vector2i(7, -3))
	assert_eq(cells[0], Vector2i(0, 0))
	assert_eq(cells[cells.size() - 1], Vector2i(7, -3))
	for i: int in range(1, cells.size()):
		var d: Vector2i = cells[i] - cells[i - 1]
		assert_true(absi(d.x) <= 1 and absi(d.y) <= 1, "8-connected")


# --- Boss bar ---

func test_boss_bar_visibility_rule() -> void:
	var f: CombatFixture = CombatFixture.new(7, 60)
	var troll: EntityState = f.with_ai(f.enemy(&"forest_troll", f.center() + Vector2(100, 0)))
	var def: EnemyDef = Enemies.def_of(troll)
	assert_null(BossBar.boss_for(f.state, 1), "full HP, not engaged: hidden")
	troll.ai[EnemyAI.KEY_TARGET] = 1.0
	assert_eq(BossBar.boss_for(f.state, 1), troll, "engaged with player 1")
	assert_null(BossBar.boss_for(f.state, 2), "not another player's")
	troll.ai[EnemyAI.KEY_TARGET] = 0.0
	troll.hp = def.hp - 10
	assert_eq(BossBar.boss_for(f.state, 1), troll, "damaged and near")
	troll.position = f.player.position + Vector2(20 * 16 + 1, 0)
	assert_null(BossBar.boss_for(f.state, 1), "damaged but beyond 20 tiles")
	troll.position = f.player.position + Vector2(20 * 16, 0)
	assert_eq(BossBar.boss_for(f.state, 1), troll, "exactly 20 tiles")
	troll.hp = 0
	assert_null(BossBar.boss_for(f.state, 1), "dead")
	var wolf: EntityState = f.with_ai(f.enemy(&"wolf", f.center() + Vector2(20, 0)))
	wolf.ai[EnemyAI.KEY_TARGET] = 1.0
	wolf.hp = 1
	assert_null(BossBar.boss_for(f.state, 1), "not a boss")
	assert_eq(BossBar.fill_width(1.0, 400), 1, "at least 1 px while alive")
	assert_eq(BossBar.fill_width(200.0, 400), BossBar.WIDTH / 2)
	assert_eq(BossBar.fill_width(0.0, 400), 0)


func test_boss_bar_trail_drains_after_a_hit() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var troll: EntityState = f.with_ai(f.enemy(&"forest_troll", f.center() + Vector2(40, 0)))
	troll.ai[EnemyAI.KEY_TARGET] = 1.0
	var bar: BossBar = BossBar.new()
	bar.update_from(f.state, 1, 0.016)
	assert_true(bar.is_shown())
	assert_eq(bar.title, "Forest Troll")
	troll.hp -= 40
	bar.update_from(f.state, 1, 0.016)
	assert_eq(bar.hp, troll.hp)
	assert_eq(bar.trail_hp, float(troll.hp + 40), "trail holds")
	for i: int in 120:
		bar.update_from(f.state, 1, 1.0 / 60.0)
	assert_eq(bar.trail_hp, float(troll.hp), "then drains to the HP")
	troll.ai[EnemyAI.KEY_TARGET] = 0.0
	troll.hp = Enemies.def_of(troll).hp
	bar.update_from(f.state, 1, 0.016)
	assert_false(bar.is_shown(), "hidden when the rule fails")
	bar.free()


# --- Placement ghost / hammer ---

func _input_click() -> PlayerController.TickInput:
	var input: PlayerController.TickInput = PlayerController.TickInput.new()
	input.attack_down = true
	input.attack_pressed = true
	return input


func _controller(f: CombatFixture) -> PlayerController:
	var c: PlayerController = PlayerController.new()
	c.predicted = f.player.position
	c.previous = f.player.position
	c.facing = f.player.facing
	return c


func _places(cmds: Array[Command]) -> int:
	var n: int = 0
	for cmd: Command in cmds:
		if cmd is PlaceStructureCommand:
			n += 1
	return n


func test_ghost_gates_the_click() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	f.hold(&"wall", 5)
	var c: PlayerController = _controller(f)
	var tile: Vector2i = c.target_tile()
	assert_eq(tile, Vector2i(11, 10), "tile in front")
	var preview: BuildPreview = BuildPreview.new()
	assert_eq(preview.update_for(f.state, 1, tile), BuildPreview.MODE_PLACE)
	assert_true(preview.ghost_valid(), "free grass: green")
	assert_true(CombatInput.can_place(f.state, f.player, f.player.position, tile))
	assert_eq(_places(c.step_input(f.state, f.player, _input_click())), 1, "valid ghost: the click places")
	# Blocked tile: red ghost, nothing sent (no rejection).
	f.place_wall(tile)
	f.player.inventory.set_slot(0, ItemStack.new(&"wall", 5))
	preview.update_for(f.state, 1, tile)
	assert_true(preview.ghost.visible, "red ghost shown")
	assert_false(preview.ghost_valid(), "structure in the way: red")
	assert_false(CombatInput.can_place(f.state, f.player, f.player.position, tile))
	var c2: PlayerController = _controller(f)
	assert_eq(_places(c2.step_input(f.state, f.player, _input_click())), 0, "red ghost: no placement sent")
	# Not placeable: hidden.
	f.hold(&"iron_sword")
	assert_eq(preview.update_for(f.state, 1, tile), BuildPreview.MODE_NONE)
	assert_false(preview.ghost.visible)
	# Panel open: hidden.
	f.hold(&"wall", 5)
	preview.enabled = false
	assert_eq(preview.update_for(f.state, 1, Vector2i(11, 12)), BuildPreview.MODE_NONE)
	assert_false(preview.ghost.visible)
	preview.enabled = true
	preview.ghost.free()
	preview.remove_outline.free()
	preview.free()
	c.free()
	c2.free()


func test_hammer_outlines_what_it_removes() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	f.place_wall(Vector2i(11, 10))
	f.hold(&"hammer")
	var preview: BuildPreview = BuildPreview.new()
	assert_eq(preview.update_for(f.state, 1, Vector2i(11, 10)), BuildPreview.MODE_REMOVE)
	assert_true(preview.remove_outline.visible)
	assert_eq(preview.remove_outline.position, Vector2(11 * 16, 10 * 16))
	assert_false(preview.ghost.visible)
	assert_eq(preview.update_for(f.state, 1, Vector2i(11, 11)), BuildPreview.MODE_NONE, "nothing to remove")
	assert_false(preview.remove_outline.visible)
	assert_eq(DashedTileOutline.dash_pixels().size(), 30, "half of the 60 border pixels")
	f.player.hp = 0
	f.player.fainted = true
	assert_eq(BuildPreview.mode_for(f.state, 1, Vector2i(11, 10)), BuildPreview.MODE_NONE, "fainted")
	preview.ghost.free()
	preview.remove_outline.free()
	preview.free()


# --- Enemy view reactions ---

func test_windup_released_by_the_attack_event() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var troll: EntityState = Enemies.spawn(state, &"forest_troll", Vector2(100, 100))
	var view: EnemyView = EnemyView.new()
	view.setup(troll, 0)
	assert_true(view.play_windup(&"smash", 24))
	view.visual._advance(24.0 / 20.0, Engine.get_process_frames() + 1)
	assert_true(view.visual.is_winding_up(), "held past the wind-up time (slack) until the event")
	assert_true(view.on_attacked(&"smash"))
	assert_false(view.visual.is_winding_up(), "released")
	assert_eq(view.visual.current_frame(), 1, "first strike frame")
	assert_true(view.on_attacked(&"slam"), "no pose held: plays the strike")
	assert_eq(view.visual.get_action(), &"attack_b")
	view.free()


func test_notice_marker_and_crumble() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var skel: EntityState = Enemies.spawn(state, &"skeleton", Vector2(100, 100))
	var enemies: EnemiesView = EnemiesView.new()
	enemies.sync(state)
	var view: EnemyView = enemies.view_of(skel.id)
	enemies.on_enemy_state_changed(skel.id, EnemyAI.STATE_NOTICE)
	var marker: EnemyMarker = null
	for child: Node in view.get_children():
		if child is EnemyMarker:
			marker = child
	if assert_not_null(marker, "a ! pops"):
		assert_eq(marker.kind, EnemyMarker.KIND_NOTICE)
		assert_eq(EnemyMarker.pop_offset(0.0), EnemyMarker.POP_FROM_PX)
		assert_eq(EnemyMarker.pop_offset(0.07), -1)
		assert_eq(EnemyMarker.pop_offset(0.2), 0)
	enemies.on_enemy_despawned(skel.id, "far")
	assert_false(view.is_dying(), "far: no effect (removed by the next sync)")
	enemies.on_enemy_despawned(skel.id, "dawn")
	assert_true(view.is_crumbling(), "dawn: crumbles")
	assert_eq(enemies.count(), 0, "left the diff")
	for i: int in 40:
		view.update_visual(1.0 / 60.0)
	assert_true(view.is_queued_for_deletion(), "freed after the crumble")
	var chips: CrumbleFx = null
	for child: Node in enemies.get_children():
		if child is CrumbleFx:
			chips = child
	if assert_not_null(chips, "bone chips spawned"):
		for i: int in 30:
			chips.advance(1.0 / 60.0)
		for chip: CrumbleFx.Chip in chips.chips:
			assert_true(chip.pos.y <= chip.floor_y + 0.001, "chips stay above their ground line")
	enemies.free()
