extends TestCase
## HudModel (task 7): clock text and icon, interaction verbs, hotbar binding, quest
## objective counts, the interaction prompt's placement (task 23d: off the target's
## bracket bounds, with its pointer) and (task 19a) the NPC "Talk" verb.
## Pure helpers, no rendering.

const SCREEN: Vector2i = Vector2i(480, 270)
const PROMPT: Vector2i = Vector2i(40, 13)
## A plain one-tile target's bracket bounds (screen px).
const TILE_BOUNDS: Rect2i = Rect2i(232, 120, 16, 16)
## Panel bottom to bounds top above (pointer, gap, bracket reach), and bounds bottom
## (or right) to panel edge below (or beside): the bracket shadow as well.
const ABOVE: int = HudModel.PROMPT_POINTER + HudModel.PROMPT_GAP + HudModel.BRACKET_REACH
const BELOW: int = HudModel.PROMPT_POINTER + HudModel.PROMPT_GAP + HudModel.BRACKET_REACH \
		+ HudModel.BRACKET_SHADOW


func _clock(day: int, hour: int, minute: int) -> ClockState:
	var clock: ClockState = ClockState.new()
	clock.day = day
	clock.tick_in_day = ClockState.ticks_at(hour, minute)
	return clock


func _target(kind: StringName, id: StringName, stage: int = -1) -> Dictionary:
	var target: Dictionary = {"tile": Vector2i(3, 4), "kind": kind, "id": id}
	if stage >= 0:
		target["stage"] = stage
	return target


func test_clock_text_formats_day_and_time() -> void:
	assert_eq(HudModel.clock_text(ClockState.new()), "Day 1 07:00", "new game")
	assert_eq(HudModel.clock_text(_clock(3, 12, 0)), "Day 3 12:00")
	assert_eq(HudModel.clock_text(_clock(12, 5, 0)), "Day 12 05:00", "tick 0 is 05:00")
	assert_eq(HudModel.clock_text(_clock(2, 0, 0)), "Day 2 00:00", "midnight")


func test_clock_minutes_step_by_ten() -> void:
	assert_eq(HudModel.clock_text(_clock(1, 12, 7)), "Day 1 12:00")
	assert_eq(HudModel.clock_text(_clock(1, 12, 10)), "Day 1 12:10")
	assert_eq(HudModel.clock_text(_clock(1, 23, 59)), "Day 1 23:50")
	var last: ClockState = ClockState.new()
	last.day = 4
	last.tick_in_day = ClockState.TICKS_PER_DAY - 1
	assert_eq(HudModel.clock_text(last), "Day 4 04:50", "last tick of the day")


func test_clock_text_changes_once_per_step() -> void:
	var changes: int = 0
	var previous: String = ""
	var clock: ClockState = ClockState.new()
	for tick: int in ClockState.TICKS_PER_DAY:
		clock.tick_in_day = tick
		var text: String = HudModel.clock_text(clock)
		if text != previous:
			changes += 1
			previous = text
	@warning_ignore("integer_division")
	assert_eq(changes, 24 * 60 / HudModel.CLOCK_MINUTE_STEP, "one change per 10 in-game minutes")


func test_sun_by_day_and_dawn_moon_at_dusk_and_night() -> void:
	assert_false(HudModel.shows_moon(ClockState.PHASE_DAWN))
	assert_false(HudModel.shows_moon(ClockState.PHASE_DAY))
	assert_true(HudModel.shows_moon(ClockState.PHASE_DUSK))
	assert_true(HudModel.shows_moon(ClockState.PHASE_NIGHT))


func test_node_verbs_follow_the_tool() -> void:
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"oak_tree")), "Chop")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"pine_tree")), "Chop")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"rock")), "Mine")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"iron_rock")), "Mine")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"berry_bush")), "Pick",
			"hand node that depletes to a picked bush")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"fiber_grass")), "Gather")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NODE, &"clay")), "Gather")
	assert_eq(HudModel.node_verb(null), "Gather", "unknown node")


func test_every_node_has_a_verb() -> void:
	for id: StringName in ContentDB.node_ids():
		assert_false(HudModel.interaction_verb(_target(Interaction.KIND_NODE, id)).is_empty(), str(id))


func test_crop_verb_only_when_mature() -> void:
	var wheat: CropDef = ContentDB.crop(&"wheat")
	if not assert_not_null(wheat):
		return
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_CROP, &"wheat", wheat.final_stage())), "Harvest")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_CROP, &"wheat", 0)), "", "growing: no prompt")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_CROP, &"no_such_crop", 9)), "")


func test_structure_verbs_follow_the_interaction() -> void:
	var door: Dictionary = _target(Interaction.KIND_STRUCTURE, &"door")
	assert_eq(HudModel.interaction_verb(door, false), "Open", "closed door")
	assert_eq(HudModel.interaction_verb(door, true), "Close", "open door")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_STRUCTURE, &"chest")), "Open")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_STRUCTURE, &"bed")), "Sleep")
	for id: StringName in [&"wall", &"fence", &"workbench", &"campfire", &"torch"]:
		assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_STRUCTURE, id)), "",
				"%s: E does nothing, no prompt" % id)
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_STRUCTURE, &"no_such_thing")), "")


func test_npcs_say_talk_and_the_prompt_hides_in_a_dialogue() -> void:
	var fx: NpcFixture = NpcFixture.new()
	fx.freeze_npcs()
	var target: Dictionary = Interaction.target(fx.state, 1)
	assert_eq(target["kind"], Interaction.KIND_NPC, "facing the Hermit")
	assert_eq(HudModel.interaction_verb(target), HudModel.VERB_TALK)
	assert_eq(HudModel.VERB_TALK, "Talk")
	assert_true(HudModel.shows_prompt(fx.player))
	fx.talk(&"hermit")
	assert_false(HudModel.shows_prompt(fx.player), "hidden in a dialogue")
	fx.run(CloseDialogueCommand.new())
	assert_true(HudModel.shows_prompt(fx.player))
	fx.player.fainted = true
	assert_false(HudModel.shows_prompt(fx.player), "hidden while fainted")
	fx.player.fainted = false
	fx.player.sleeping = true
	assert_false(HudModel.shows_prompt(fx.player), "hidden while waiting in bed")


func test_dwelling_and_nothing() -> void:
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_DWELLING, &"hermit")), "",
			"no prompt: E does nothing on a dwelling")
	assert_eq(HudModel.interaction_verb(_target(Interaction.KIND_NONE, &"")), "")
	assert_eq(HudModel.interaction_verb({}), "", "empty target")
	assert_false(HudModel.shows_outline(_target(Interaction.KIND_DWELLING, &"hermit")), "no outline on a dwelling")
	assert_false(HudModel.shows_outline(_target(Interaction.KIND_NONE, &"")), "none on nothing")
	assert_false(HudModel.shows_outline({}), "none on an empty target")
	for kind: StringName in [Interaction.KIND_NODE, Interaction.KIND_STRUCTURE, Interaction.KIND_CROP,
			Interaction.KIND_NPC]:
		assert_true(HudModel.shows_outline(_target(kind, &"x")), "outline on %s" % kind)


func test_hotbar_binds_inventory_slots_0_to_7() -> void:
	var inv: Inventory = Inventory.new()
	inv.set_slot(0, ItemStack.new(&"stone_axe", 1))
	inv.set_slot(3, ItemStack.new(&"wood", 14))
	inv.set_slot(7, ItemStack.new(&"watering_can", 1))
	inv.set_slot(8, ItemStack.new(&"stone", 5))
	var views: Array[Dictionary] = HudModel.hotbar_slots(inv)
	assert_eq(views.size(), Inventory.HOTBAR_SIZE)
	assert_eq(views[0], {"icon": &"stone_axe", "count": 1})
	assert_eq(views[1], {"icon": &"", "count": 0}, "empty slot")
	assert_eq(views[3], {"icon": &"wood", "count": 14})
	assert_eq(views[7], {"icon": &"watering_can_empty", "count": 1}, "icon from ItemDef.icon, not the id")
	for view: Dictionary in views:
		assert_ne(view["icon"], &"stone", "slot 8 is not on the hotbar")


func test_hotbar_slot_of_unknown_item_falls_back_to_its_id() -> void:
	var inv: Inventory = Inventory.new()
	inv.set_slot(2, ItemStack.new(&"mystery", 2))
	assert_eq(HudModel.hotbar_slot(inv, 2), {"icon": &"mystery", "count": 2})


func test_objective_counts() -> void:
	assert_eq(HudModel.objective_count(3, 10), "3/10")
	assert_eq(HudModel.objective_count(12, 10), "10/10", "capped at need")
	assert_eq(HudModel.objective_count(-1, 5), "0/5")
	assert_eq(HudModel.objective_count(0, 1), "", "one-step objective: no count")
	assert_false(HudModel.objective_done(9, 10))
	assert_true(HudModel.objective_done(10, 10))
	assert_true(HudModel.objective_done(1, 1))
	assert_false(HudModel.objective_done(0, 0), "need 0 counts as 1")


func test_prompt_above_the_bracket_bounds_facing_up() -> void:
	var pos: Vector2i = HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.UP, SCREEN)
	assert_eq(pos, Vector2i(232 + 8 - 20, 120 - ABOVE - PROMPT.y), "centred above the brackets")
	assert_eq(HudModel.prompt_side(Vector2i.UP), HudModel.PROMPT_ABOVE)
	var odd: Vector2i = HudModel.prompt_position(TILE_BOUNDS, Vector2i(41, 13), Vector2i.UP, SCREEN)
	assert_eq(odd.x, 232 - 13, "odd width: whole pixels, rounded down")
	# Task 23d: a tall target (an oak's crown) puts the prompt over its art, not its tile.
	var oak: Rect2i = Rect2i(226, 92, 28, 44)
	var over: Vector2i = HudModel.prompt_position(oak, PROMPT, Vector2i.UP, SCREEN)
	assert_eq(over, Vector2i(226 + 14 - 20, 92 - ABOVE - PROMPT.y), "above the crown's brackets")
	assert_eq(over.y + PROMPT.y + HudModel.PROMPT_POINTER + HudModel.PROMPT_GAP,
			oak.position.y - HudModel.BRACKET_REACH, "pointer tip PROMPT_GAP px over the bracket line")


func test_prompt_moves_away_from_the_player() -> void:
	assert_eq(HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.DOWN, SCREEN),
			Vector2i(232 + 8 - 20, 136 + BELOW), "facing down: below the brackets")
	assert_eq(HudModel.prompt_side(Vector2i.DOWN), HudModel.PROMPT_BELOW)
	assert_eq(HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.RIGHT, SCREEN),
			Vector2i(232, 120 - ABOVE - PROMPT.y), "facing right: left-aligned to the bounds")
	assert_eq(HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.LEFT, SCREEN),
			Vector2i(248 - PROMPT.x, 120 - ABOVE - PROMPT.y), "facing left: right-aligned")


func test_the_sign_of_an_animal_goes_by_where_it_stands() -> void:
	assert_eq(HudModel.direction_to(Vector2(3, -14), Vector2i.RIGHT), Vector2i.UP, "above, although the player looks right")
	assert_eq(HudModel.direction_to(Vector2(-9, 4), Vector2i.UP), Vector2i.LEFT)
	assert_eq(HudModel.direction_to(Vector2(2, 9), Vector2i.UP), Vector2i.DOWN)
	assert_eq(HudModel.direction_to(Vector2.ZERO, Vector2i.LEFT), Vector2i.LEFT)


func test_npc_prompt_keeps_clear_of_the_bubble_and_label() -> void:
	var npc: Rect2i = Rect2i(234, 104, 12, 32)
	assert_eq(HudModel.prompt_position(npc, PROMPT, Vector2i.RIGHT, SCREEN, true),
			Vector2i(234, 136 + BELOW), "facing right: below, left-aligned")
	assert_eq(HudModel.prompt_position(npc, PROMPT, Vector2i.LEFT, SCREEN, true),
			Vector2i(246 - PROMPT.x, 136 + BELOW), "facing left: below, right-aligned")
	assert_eq(HudModel.prompt_position(npc, PROMPT, Vector2i.DOWN, SCREEN, true),
			Vector2i(234 + 6 - 20, 136 + BELOW), "facing down: below, centred")
	var up: Vector2i = HudModel.prompt_position(npc, PROMPT, Vector2i.UP, SCREEN, true)
	assert_eq(up, Vector2i(246 + BELOW, 104 + floori((32 - PROMPT.y) / 2.0)),
			"facing up: beside the brackets on the right (the player stands below)")
	assert_eq(HudModel.prompt_side(Vector2i.UP, true), HudModel.PROMPT_RIGHT)
	for facing: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var pos: Vector2i = HudModel.prompt_position(npc, PROMPT, facing, SCREEN, true)
		assert_true(pos.y > npc.position.y, "never above the NPC (facing %s)" % facing)


func test_prompt_pointer_aims_at_the_target() -> void:
	var pos: Vector2i = HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.UP, SCREEN)
	assert_eq(HudModel.prompt_pointer(TILE_BOUNDS, pos, PROMPT, HudModel.PROMPT_ABOVE), 20,
			"centred prompt: pointer at the middle")
	var right: Vector2i = HudModel.prompt_position(TILE_BOUNDS, PROMPT, Vector2i.RIGHT, SCREEN)
	assert_eq(HudModel.prompt_pointer(TILE_BOUNDS, right, PROMPT, HudModel.PROMPT_ABOVE), 8,
			"left-aligned prompt: pointer over the tile's centre")
	var far: Rect2i = Rect2i(-30, 100, 16, 16)
	var clamped: Vector2i = HudModel.prompt_position(far, PROMPT, Vector2i.UP, SCREEN)
	assert_eq(HudModel.prompt_pointer(far, clamped, PROMPT, HudModel.PROMPT_ABOVE), HudModel.POINTER_INSET,
			"kept on the panel, clear of its corners")
	var npc: Rect2i = Rect2i(234, 104, 12, 32)
	var beside: Vector2i = HudModel.prompt_position(npc, PROMPT, Vector2i.UP, SCREEN, true)
	assert_eq(HudModel.prompt_pointer(npc, beside, PROMPT, HudModel.PROMPT_RIGHT), 120 - beside.y,
			"beside: pointer level with the NPC's middle")


func test_prompt_stays_on_screen() -> void:
	var m: int = HudModel.PROMPT_SCREEN_MARGIN
	var p: int = HudModel.PROMPT_POINTER
	assert_eq(HudModel.prompt_position(Rect2i(-4, 2, 16, 16), PROMPT, Vector2i.UP, SCREEN), Vector2i(m, m))
	assert_eq(HudModel.prompt_position(Rect2i(470, 262, 16, 16), PROMPT, Vector2i.DOWN, SCREEN),
			Vector2i(SCREEN.x - PROMPT.x - m, SCREEN.y - PROMPT.y - m))
	assert_eq(HudModel.prompt_position(Rect2i(200, 300, 16, 16), PROMPT, Vector2i.UP, SCREEN).y,
			SCREEN.y - PROMPT.y - p - m, "above: room for the pointer under it")
	assert_eq(HudModel.prompt_position(Rect2i(200, -60, 16, 16), PROMPT, Vector2i.DOWN, SCREEN).y,
			m + p, "below: room for the pointer over it")
