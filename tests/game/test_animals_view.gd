extends TestCase
## Animals on the map (SPEC 11.3, 11.11): which sheet, pose and mark an animal shows, one
## view per animal through all changes of the state, its events, its bubble and the frames of
## a dragon egg. Without rendering: nodes are not in the tree, frames are driven by hand.

const FRAME: float = 1.0 / 60.0

var f: CombatFixture
var view: AnimalsView


func before_each() -> void:
	f = CombatFixture.new()
	view = AnimalsView.new()


func after_each() -> void:
	view.free()


func _animal(def_id: StringName, offset: Vector2 = Vector2(40, 0), owner: int = 0) -> EntityState:
	return Animals.spawn(f.state, def_id, f.player.position + offset, owner)


func _tick() -> void:
	f.state.tick += 1
	view.sync(f.state)


func _event(type: StringName, animal: EntityState, data: Dictionary = {}, player_id: int = 1) -> void:
	data["entity_id"] = animal.id
	data["def_id"] = animal.def_id
	view.on_event(GameEvent.new(type, data, player_id))


## `seconds` of frames with a sync every third frame (20 Hz).
func _run(seconds: float) -> void:
	for i: int in int(ceilf(seconds / FRAME)):
		if i % 3 == 0:
			_tick()
		for id: int in f.state.entities:
			var shown: AnimalView = view.view_of(id)
			if shown != null:
				shown.update_visual(FRAME)


# --- which picture ----------------------------------------------------------------------

func test_every_animal_has_its_sheets_with_the_frames_the_view_needs() -> void:
	for id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(id)
		for baby: bool in [false, true]:
			var sheet: StringName = AnimalLooks.pick_sheet(def.sprite, baby, false, false, false)
			assert_true(AnimalLooks.has_sheet(sheet), "sheet %s of %s" % [sheet, id])


func test_the_sheet_follows_what_happened_to_the_animal() -> void:
	assert_eq(AnimalLooks.pick_sheet(&"cow", false, false, false, false), &"cow")
	assert_eq(AnimalLooks.pick_sheet(&"cow", true, true, false, false), &"cow_baby")
	assert_eq(AnimalLooks.pick_sheet(&"cow", false, true, false, false), &"cow", "no other coat")
	assert_eq(AnimalLooks.pick_sheet(&"sheep", false, false, false, false), &"sheep", "wild: wool")
	assert_eq(AnimalLooks.pick_sheet(&"sheep", false, true, false, false), &"sheep_shorn", "tamed, wool not back yet")
	assert_eq(AnimalLooks.pick_sheet(&"sheep", false, true, true, false), &"sheep")
	assert_eq(AnimalLooks.pick_sheet(&"horse", false, true, false, true), &"horse_saddled")
	assert_eq(AnimalLooks.pick_sheet(&"wolf", false, true, false, false), &"wolf_tame")
	assert_eq(AnimalLooks.pick_sheet(&"wolf", false, true, true, false), &"wolf_tame")
	assert_eq(AnimalLooks.pick_sheet(&"rabbit", true, false, false, false), &"rabbit", "no baby sheet: itself")


func test_a_sheep_changes_its_coat_while_it_is_shown() -> void:
	var sheep: EntityState = _animal(&"sheep", Vector2(40, 0), 1)
	_tick()
	var shown: AnimalView = view.view_of(sheep.id)
	assert_eq(shown.visual.sheet_id, &"sheep_shorn")
	assert_eq(shown.bubble.mark(), AnimalLooks.MARK_NONE)
	sheep.data[Animals.KEY_PRODUCT] = true
	_tick()
	assert_eq(shown.visual.sheet_id, &"sheep")
	assert_eq(shown.bubble.mark(), AnimalLooks.MARK_PRODUCT, "the wool can be taken")
	assert_true(shown.bubble.visible)
	sheep.data[Animals.KEY_PRODUCT] = false
	_tick()
	assert_eq(shown.visual.sheet_id, &"sheep_shorn")
	assert_false(shown.bubble.visible)


func test_poses() -> void:
	var cow: AnimatedCharacter = AnimatedCharacter.new()
	cow.setup(&"cow")
	assert_eq(AnimalLooks.pose_for(cow, AnimalSystem.STATE_EAT, false, false), AnimalLooks.EAT_ACTION)
	assert_eq(AnimalLooks.pose_for(cow, AnimalSystem.STATE_EAT, false, true), &"", "it walks to it first")
	assert_eq(AnimalLooks.pose_for(cow, AnimalSystem.STATE_IDLE, false, false), &"")
	var wolf: AnimatedCharacter = AnimatedCharacter.new()
	wolf.setup(&"wolf_tame")
	assert_eq(AnimalLooks.pose_for(wolf, AnimalSystem.STATE_IDLE, true, false), AnimalLooks.SIT_ACTION, "told to stay")
	assert_eq(AnimalLooks.pose_for(wolf, AnimalSystem.STATE_DOWN, false, false), AnimalLooks.SIT_ACTION)
	assert_eq(AnimalLooks.pose_for(cow, AnimalSystem.STATE_DOWN, false, false), AnimalLooks.HURT_ACTION, "cannot sit")
	cow.free()
	wolf.free()


func test_a_pose_goes_round_until_the_state_ends_it() -> void:
	var cow: EntityState = _animal(&"cow")
	cow.ai_state = AnimalSystem.STATE_EAT
	_run(2.0)
	var shown: AnimalView = view.view_of(cow.id)
	assert_eq(shown.pose(), AnimalLooks.EAT_ACTION)
	assert_eq(shown.visual.get_action(), AnimalLooks.EAT_ACTION, "still eating")
	_event(&"animal_hit", cow, {"damage": 3, "hp_left": cow.hp - 3})
	assert_eq(shown.visual.get_action(), AnimalLooks.HURT_ACTION)
	_run(1.0)
	assert_eq(shown.visual.get_action(), AnimalLooks.EAT_ACTION, "and it goes on")
	cow.ai_state = AnimalSystem.STATE_IDLE
	_run(0.3)
	assert_eq(shown.visual.get_action(), &"")


# --- one view per animal ----------------------------------------------------------------

func test_views_come_and_go_with_the_state() -> void:
	var cow: EntityState = _animal(&"cow")
	var hen: EntityState = _animal(&"chicken", Vector2(-40, 0))
	Enemies.spawn(f.state, &"slime", Vector2(300, 300))
	view.sync(f.state)
	assert_eq(view.count(), 2, "no view for an enemy")
	var shown: AnimalView = view.view_of(cow.id)
	assert_eq(shown.position, InterpolatedBody.pixel_round(cow.position))
	f.state.entities.erase(cow.id)
	_tick()
	assert_null(view.view_of(cow.id))
	assert_true(shown.is_queued_for_deletion())
	assert_not_null(view.view_of(hen.id))
	# Nothing breaks when its events come late.
	_event(&"animal_hit", cow, {"damage": 3, "hp_left": 1})
	_event(&"animal_petted", cow)


func test_walking_and_facing_follow_the_ticks() -> void:
	var cow: EntityState = _animal(&"cow")
	_run(1.0)
	var shown: AnimalView = view.view_of(cow.id)
	for i: int in 12:
		cow.position += Vector2(-2, 0)
		cow.facing = Vector2i.LEFT
		_tick()
		shown._move(FRAME * 3.0)
		shown.update_visual(FRAME * 3.0)
	assert_eq(shown.visual.current_animation(), &"walk_left")
	_run(1.0)
	shown._move(FRAME)
	assert_eq(shown.visual.current_animation(), &"idle_left", "it stands again")
	assert_eq(shown.position, shown.position.round(), "whole pixels")


func test_resync_keeps_the_same_animals_and_drops_the_rest() -> void:
	var cow: EntityState = _animal(&"cow")
	var pig: EntityState = _animal(&"pig", Vector2(60, 0))
	view.sync(f.state)
	var shown: AnimalView = view.view_of(cow.id)
	# Another state object, as a client gets it, without the pig.
	var copy: GameState = CombatFixture.new().state
	copy.entities[cow.id] = EntityState.from_dict(cow.to_dict())
	view.resync(copy)
	view.sync(copy)
	assert_true(view.view_of(cow.id) == shown, "no blinking")
	assert_eq(view.count(), 1)
	assert_null(view.view_of(pig.id))


func test_a_view_off_the_screen_sleeps_and_wakes_up_right() -> void:
	var sheep: EntityState = _animal(&"sheep", Vector2(40, 0), 1)
	view.sync(f.state)
	var shown: AnimalView = view.view_of(sheep.id)
	shown.set_awake(false)
	assert_false(shown.visible)
	assert_false(shown.is_processing())
	assert_false(shown.is_shown())
	sheep.data[Animals.KEY_PRODUCT] = true
	sheep.position += Vector2(20, 0)
	_tick()
	assert_true(shown.visible, "no camera here: it wakes up")
	assert_eq(shown.visual.sheet_id, &"sheep")


func test_a_ridden_horse_is_drawn_by_its_rider() -> void:
	var horse: EntityState = _animal(&"horse", Vector2(10, 0), 1)
	horse.data[Animals.KEY_SADDLED] = true
	view.sync(f.state)
	var shown: AnimalView = view.view_of(horse.id)
	assert_true(shown.is_shown())
	horse.data[Animals.KEY_RIDER] = 1.0
	_tick()
	assert_true(shown.is_ridden())
	assert_false(shown.visible)
	assert_eq(view.bounds_of(horse.id), Rect2i(), "no player view here")
	horse.data[Animals.KEY_RIDER] = 0.0
	_tick()
	assert_true(shown.visible)
	assert_true(view.bounds_of(horse.id).size.x > 0)


# --- events -----------------------------------------------------------------------------

func test_feeding_shows_how_far_the_taming_is() -> void:
	var horse: EntityState = _animal(&"horse")
	view.sync(f.state)
	var shown: AnimalView = view.view_of(horse.id)
	_event(&"animal_fed", horse, {"feedings": 1, "tamed": false})
	assert_eq(shown.bubble.hearts_shown(), Vector2i(1, 3))
	_event(&"animal_fed", horse, {"feedings": 2, "tamed": false})
	assert_eq(shown.bubble.hearts_shown(), Vector2i(2, 3))
	_event(&"animal_tamed", horse)
	assert_eq(shown.bubble.hearts_shown(), Vector2i(3, 3))


func test_looking_shows_its_food_only_to_who_looked() -> void:
	var pig: EntityState = _animal(&"pig")
	view.sync(f.state)
	var bubble: AnimalBubble = view.view_of(pig.id).bubble
	_event(&"animal_looked", pig, {"food": &"carrot"}, 2)
	assert_false(bubble.visible)
	_event(&"animal_looked", pig, {"food": &"carrot"}, 1)
	assert_true(bubble.visible)
	_run(AnimalsView.FOOD_SECONDS + 0.1)
	assert_false(bubble.visible, "it goes away by itself")


func test_events_about_an_animal_that_is_not_drawn_yet_wait_for_it() -> void:
	var foal: EntityState = _animal(&"horse")
	_event(&"animal_fed", foal, {"feedings": 1, "tamed": false})
	view.sync(f.state)
	assert_eq(view.view_of(foal.id).bubble.hearts_shown(), Vector2i(1, 3))


func test_a_hunted_animal_leaves_its_view_for_a_moment() -> void:
	var cow: EntityState = _animal(&"cow")
	view.sync(f.state)
	var shown: AnimalView = view.view_of(cow.id)
	_event(&"animal_killed", cow)
	f.state.entities.erase(cow.id)
	_tick()
	assert_null(view.view_of(cow.id))
	assert_true(shown.is_dying())
	assert_false(shown.is_queued_for_deletion(), "it fades first")
	for i: int in 60:
		if not shown.is_queued_for_deletion():
			shown.update_visual(FRAME)
	assert_true(shown.is_queued_for_deletion())


func test_the_health_bar_shows_only_when_hurt() -> void:
	var wolf: EntityState = _animal(&"wolf", Vector2(40, 0), 1)
	view.sync(f.state)
	var shown: AnimalView = view.view_of(wolf.id)
	assert_false(shown.hp_bar.visible)
	wolf.hp -= 5
	_tick()
	assert_true(shown.hp_bar.visible)
	wolf.hp += 5
	_tick()
	assert_false(shown.hp_bar.visible)


func test_a_pet_attacks_towards_its_target_and_lies_down_when_beaten() -> void:
	var wolf: EntityState = _animal(&"wolf", Vector2(40, 0), 1)
	view.sync(f.state)
	var shown: AnimalView = view.view_of(wolf.id)
	_event(&"pet_attacked", wolf, {"aim": Vector2(-1, 0.2)})
	assert_eq(shown.visual.get_action(), AnimalLooks.ATTACK_ACTION)
	assert_eq(shown.visual.get_facing(), Vector2i.LEFT)
	_run(0.5)
	assert_eq(shown.visual.get_action(), &"")
	wolf.ai_state = AnimalSystem.STATE_DOWN
	_run(0.2)
	assert_eq(shown.pose(), AnimalLooks.SIT_ACTION)
	assert_eq(shown.bubble.mark(), AnimalLooks.MARK_DOWN)


func test_flash_is_calm_with_reduced_flashing() -> void:
	var cow: EntityState = _animal(&"cow")
	view.sync(f.state)
	var was: bool = AccessOptions.reduce_flashing
	AccessOptions.reduce_flashing = true
	_event(&"animal_hit", cow, {"damage": 3, "hp_left": 5})
	var shown: AnimalView = view.view_of(cow.id)
	assert_true(shown.visual.is_flashing())
	var sprite: CanvasItem = shown.visual.get_child(0) as CanvasItem
	var color: Color = (sprite.material as ShaderMaterial).get_shader_parameter(&"flash_color")
	assert_true(color.a < 0.5, "a faint tint")
	AccessOptions.reduce_flashing = was


# --- brackets ---------------------------------------------------------------------------

func test_brackets_fit_the_body_as_it_stands() -> void:
	var horse: EntityState = _animal(&"horse")
	horse.facing = Vector2i.DOWN
	view.sync(f.state)
	var front: Rect2i = view.bounds_of(horse.id)
	horse.facing = Vector2i.LEFT
	_run(0.5)
	var side: Rect2i = view.bounds_of(horse.id)
	assert_true(side.size.x > front.size.x, "a horse is longer from the side: %s %s" % [front, side])
	assert_true(side.end.y <= int(view.view_of(horse.id).position.y) + 1, "not over its feet")


# --- the egg ----------------------------------------------------------------------------

func test_egg_frames_follow_its_day_by_the_fire() -> void:
	assert_eq(AnimalLooks.egg_frame(0.0, false, 0.7), AnimalLooks.EGG_WHOLE, "cold")
	assert_eq(AnimalLooks.egg_frame(0.1, true, 0.1), AnimalLooks.EGG_WARM)
	assert_eq(AnimalLooks.egg_frame(0.1, true, 0.7), AnimalLooks.EGG_WHOLE, "it glows")
	assert_eq(AnimalLooks.egg_frame(0.5, true, 0.0), AnimalLooks.EGG_CRACK_LIGHT)
	assert_eq(AnimalLooks.egg_frame(0.95, true, 0.0), AnimalLooks.EGG_CRACK_HEAVY)


func test_an_egg_shakes_only_near_the_end() -> void:
	var early: int = 0
	var late: int = 0
	for i: int in 400:
		early += absi(AnimalLooks.egg_shake(0.5, float(i) * 0.02))
		var by: int = AnimalLooks.egg_shake(0.95, float(i) * 0.02)
		assert_true(absi(by) <= 1)
		late += absi(by)
	assert_eq(early, 0)
	assert_true(late > 0)
