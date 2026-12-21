extends TestCase
## Task 16a views, without rendering (nodes not in the tree, frames driven by hand):
## damage-number stacking and life, the enemy HP bar rule, enemy view diffing and
## death, enemy wind-up action choice, projectile direction frames, screen shake and the
## HUD's skill cooldown fraction.


# --- DamageNumbers ---

func test_numbers_at_one_anchor_stack_without_overlapping() -> void:
	var numbers: DamageNumbers = DamageNumbers.new()
	var anchor: Vector2 = Vector2(100, 50)
	var first: DamageNumbers.Entry = numbers.add_damage(12, false, anchor)
	numbers.advance(0.05)
	var second: DamageNumbers.Entry = numbers.add_damage(7, false, anchor)
	var third: DamageNumbers.Entry = numbers.add_damage(30, true, anchor)
	assert_eq(first.start, anchor, "the first starts at the anchor")
	var boxes: Array[Rect2] = [first.rect(), second.rect(), third.rect()]
	for i: int in boxes.size():
		for j: int in range(i + 1, boxes.size()):
			assert_false(boxes[i].intersects(boxes[j]), "boxes %d and %d overlap at the start" % [i, j])
	numbers.advance(0.3)
	assert_false(first.rect().intersects(second.rect()), "still apart while rising together")
	assert_eq(first.rect().position, first.rect().position.floor(), "whole pixels")
	numbers.free()


func test_number_rises_fades_and_expires() -> void:
	var numbers: DamageNumbers = DamageNumbers.new()
	var e: DamageNumbers.Entry = numbers.add_damage(5, false, Vector2(10, 40))
	var y0: float = e.rect().position.y
	assert_eq(e.color, DamageNumbers.WHITE)
	assert_eq(e.size.y, ceilf(DamageNumbers.FONT.get_height(DamageNumbers.FONT_SIZE)) + 2.0,
			"outlined (SPEC 9.3): 1 px larger all round")
	numbers.advance(DamageNumbers.LIFE_SECONDS * 0.4)
	assert_eq(e.alpha(), 1.0, "opaque for the first half")
	numbers.advance(DamageNumbers.LIFE_SECONDS * 0.5)
	assert_true(e.alpha() < 1.0, "fading")
	assert_almost_eq(y0 - e.rect().position.y, floorf(DamageNumbers.RISE_PX * 0.9), 0.001, "rises linearly")
	numbers.advance(DamageNumbers.LIFE_SECONDS)
	assert_eq(numbers.entries().size(), 0, "gone after its life")
	var crit: DamageNumbers.Entry = numbers.add_damage(40, true, Vector2.ZERO)
	assert_eq(crit.color, DamageNumbers.HIGHLIGHT)
	assert_eq(crit.size, DamageNumbers.text_size("40"), "crits outlined like every text (SPEC 9.3)")
	numbers.free()


func test_stack_offset_skips_taken_spots() -> void:
	var size: Vector2 = Vector2(10, 9)
	var anchor: Vector2 = Vector2(50, 50)
	assert_eq(DamageNumbers.stack_offset(anchor, size, []), Vector2.ZERO)
	var taken: Array[Rect2] = [Rect2(Vector2(45, 41), size)]
	assert_eq(DamageNumbers.stack_offset(anchor, size, taken), Vector2(0, -9), "one line up, touching")
	taken.append(Rect2(Vector2(45, 32), size))
	assert_eq(DamageNumbers.stack_offset(anchor, size, taken), Vector2(-11, 0), "then beside it, 1 px apart")


func test_many_hits_at_once_never_overlap() -> void:
	var numbers: DamageNumbers = DamageNumbers.new()
	var boxes: Array[Rect2] = []
	for i: int in 9:
		boxes.append(numbers.add_damage(5 + i * 11, i % 3 == 0, Vector2(80, 60)).rect())
	for i: int in boxes.size():
		for j: int in range(i + 1, boxes.size()):
			assert_false(boxes[i].intersects(boxes[j]), "%d and %d" % [i, j])
	numbers.free()


# --- EnemyHpBar ---

func test_hp_bar_shows_only_after_damage() -> void:
	assert_false(EnemyHpBar.is_shown(20, 20, false), "full and never hit")
	assert_true(EnemyHpBar.is_shown(20, 20, true), "hit (even if healed)")
	assert_true(EnemyHpBar.is_shown(12, 20, false), "below full (loaded save)")
	assert_false(EnemyHpBar.is_shown(0, 20, true), "dead")
	assert_eq(EnemyHpBar.fill_width(20, 20), 16)
	assert_eq(EnemyHpBar.fill_width(10, 20), 8)
	assert_eq(EnemyHpBar.fill_width(1, 400), 1, "at least a pixel while alive")
	assert_eq(EnemyHpBar.fill_width(0, 20), 0)
	assert_eq(EnemyHpBar.offset_for(14), Vector2(-8, -19), "16 px wide, centred; 3 px gap above 14 px of art")


# --- EnemiesView ---

func test_diff() -> void:
	var d: Dictionary = EnemiesView.diff([3, 1, 7] as Array[int], [7, 2] as Array[int])
	assert_eq(d["added"], [1, 3] as Array[int])
	assert_eq(d["removed"], [2] as Array[int])


func test_views_follow_the_entities() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var view: EnemiesView = EnemiesView.new()
	var slime: EntityState = Enemies.spawn(state, &"slime", Vector2(100, 100))
	var wolf: EntityState = Enemies.spawn(state, &"wolf", Vector2(140, 100))
	GroundItems.spawn(state, &"wood", 1, Vector2(60, 60))
	view.sync(state)
	assert_eq(view.count(), 2, "enemies only")
	var slime_view: EnemyView = view.view_of(slime.id)
	assert_not_null(slime_view)
	assert_eq(slime_view.visual.sheet_id, &"slime")
	assert_false(slime_view.hp_bar.visible, "no bar before damage")
	view.sync(state)
	assert_eq(view.count(), 2, "same tick: nothing changes")
	# Hit: bar shown; next tick the wolf despawns (removed at once).
	view.on_enemy_hit(1, slime.id, 5, false, 15)
	assert_true(slime_view.hp_bar.visible)
	assert_true(slime_view.visual.is_flashing())
	state.entities.erase(wolf.id)
	state.tick += 1
	view.sync(state)
	assert_eq(view.count(), 1)
	assert_null(view.view_of(wolf.id))
	# Kill: the view leaves the diff and plays its death, then frees itself.
	view.on_enemy_killed(slime.id, &"slime", 1, 5, slime.position)
	state.entities.erase(slime.id)
	state.tick += 1
	view.sync(state)
	assert_eq(view.count(), 0)
	assert_true(slime_view.is_dying())
	assert_false(slime_view.is_queued_for_deletion(), "still showing the death")
	for i: int in 30:
		slime_view.update_visual(1.0 / 60.0)
	assert_true(slime_view.is_queued_for_deletion(), "freed after the fade")
	view.free()


func test_enemy_walks_with_its_drawn_step_and_faces_the_state() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var wolf: EntityState = Enemies.spawn(state, &"wolf", Vector2(100, 100))
	wolf.facing = Vector2i.LEFT
	var view: EnemyView = EnemyView.new()
	view.setup(wolf, 0)
	view.update_visual(0.0)
	assert_eq(view.visual.current_animation(), &"idle_left")
	wolf.position += Vector2(3.6, 0)
	wolf.facing = Vector2i.RIGHT
	view.push_state(wolf, 1)
	view._advance(0.025, Engine.get_process_frames() + 1)
	view.update_visual(0.0)
	assert_eq(view.visual.current_animation(), &"walk_right")
	assert_almost_eq(view.visual._speed_scale, 1.0, 0.001, "a step at the def's speed")
	view.free()


func test_windup_action_choice() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var troll: EntityState = Enemies.spawn(state, &"forest_troll", Vector2(100, 100))
	var view: EnemyView = EnemyView.new()
	view.setup(troll, 0)
	assert_eq(view.attack_action(&"smash"), &"attack_a", "first pattern")
	assert_eq(view.attack_action(&"slam"), &"attack_b", "second pattern")
	assert_true(view.play_windup(&"slam", 36))
	assert_true(view.visual.is_winding_up())
	view.free()
	var slime: EntityState = Enemies.spawn(state, &"slime", Vector2(60, 60))
	var slime_view: EnemyView = EnemyView.new()
	slime_view.setup(slime, 0)
	assert_eq(slime_view.attack_action(&"hop"), &"attack", "falls back to attack")
	slime_view.free()


# --- Projectiles, shake, HUD ---

func test_projectile_direction_frame() -> void:
	assert_eq(ProjectileView.direction_frame(Vector2(8, 0)), 0, "E")
	assert_eq(ProjectileView.direction_frame(Vector2(5, 5)), 1, "SE")
	assert_eq(ProjectileView.direction_frame(Vector2(0, 8)), 2, "S")
	assert_eq(ProjectileView.direction_frame(Vector2(-8, 0.1)), 4, "W")
	assert_eq(ProjectileView.direction_frame(Vector2(0, -8)), 6, "N")
	assert_eq(ProjectileView.direction_frame(Vector2(8, -7)), 7, "NE")


func test_projectile_fired_now_slides_from_its_start() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var arrow: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_PLAYER, 1, &"arrow",
			Vector2(100, 100), Vector2.RIGHT, 160.0, 160.0, 5, 0.0)
	arrow.position += arrow.velocity
	var view: ProjectileView = ProjectileView.new()
	view.setup(arrow, 5, true)
	assert_eq(view.position, Vector2(100, 100), "drawn where it was fired")
	assert_eq(view.sprite.frame, 0)
	view.free()


func test_screen_shake_is_whole_pixels_and_ends() -> void:
	var shake: ScreenShake = ScreenShake.new()
	shake.start(2, 0.15)
	var seen_nonzero: bool = false
	var t: float = 0.0
	while t < 0.14:
		var o: Vector2 = shake.advance(1.0 / 144.0)
		t += 1.0 / 144.0
		assert_eq(o, o.round(), "whole pixels")
		assert_true(absf(o.x) <= 2.0 and absf(o.y) <= 2.0, "within 2 px")
		seen_nonzero = seen_nonzero or o != Vector2.ZERO
	assert_true(seen_nonzero)
	shake.advance(0.02)
	assert_eq(shake.advance(0.0), Vector2.ZERO, "over after 0.15 s")
	assert_false(shake.is_active())
	shake.start(2, 0.15)
	shake.start(1, 0.05)
	assert_eq(shake.advance(0.0), Vector2(ScreenShake.PATTERN[0] * 2), "a weaker shake does not replace a stronger one")


func test_hud_skill_cooldown_fraction() -> void:
	var player: PlayerState = PlayerState.new(1)
	player.skill_slots[0] = &"power_strike"
	assert_eq(Hud.skill_cooldown_fraction(player, 0, 0.0), 0.0, "ready")
	assert_eq(Hud.skill_cooldown_fraction(player, 1, 0.0), 0.0, "empty slot")
	var total: int = ContentDB.skill(&"power_strike").cooldown_ticks
	player.skill_cooldowns[&"power_strike"] = total
	assert_almost_eq(Hud.skill_cooldown_fraction(player, 0, 0.0), 1.0)
	assert_almost_eq(Hud.skill_cooldown_fraction(player, 0, 0.5), (float(total) - 0.5) / float(total))
	player.skill_cooldowns[&"power_strike"] = 1
	assert_almost_eq(Hud.skill_cooldown_fraction(player, 0, 1.0), 0.0)
