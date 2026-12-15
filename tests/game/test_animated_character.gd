extends TestCase
## AnimatedCharacter: sheets built from the sidecars, facing rows, loop timing, one-shot
## actions, wind-up hold and flash (task 8a). Frames are driven with _advance().

const SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const ALL_SHEETS: Array[StringName] = [
	&"player", &"hermit", &"smith", &"farmer", &"trader",
	&"slime", &"wolf", &"skeleton", &"goblin", &"cave_bat", &"forest_troll",
]

var _char: AnimatedCharacter = null
var _frame: int = 0
var _finished: Array[StringName] = []


func before_each() -> void:
	_char = SCENE.instantiate() as AnimatedCharacter
	_frame = Engine.get_process_frames()
	_finished = []
	_char.action_finished.connect(func(action: StringName) -> void: _finished.append(action))


func after_each() -> void:
	_char.free()


func _step(delta: float) -> void:
	_frame += 1
	_char._advance(delta, _frame)


func _sprite() -> AnimatedSprite2D:
	return _char.get_node(^"Sprite") as AnimatedSprite2D


func test_every_sheet_builds_with_its_sidecar_actions() -> void:
	for id: StringName in ALL_SHEETS:
		var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(id)
		if not assert_not_null(sheet, "sheet %s" % id):
			continue
		var json: JSON = load("res://assets/placeholder/chars/%s.json" % id) as JSON
		var data: Dictionary = json.data
		var actions: Dictionary = data["actions"]
		var rows: Array = data["rows"]
		for key: Variant in actions:
			var span: Array = actions[key]
			var action: StringName = StringName(str(key))
			for row: Variant in rows:
				var anim: StringName = StringName("%s_%s" % [action, row]) if rows.size() > 1 else action
				assert_true(sheet.frames.has_animation(anim), "%s has %s" % [id, anim])
				assert_eq(sheet.frames.get_frame_count(anim), int(span[1]), "%s %s frames" % [id, anim])
		assert_false(sheet.frames.has_animation(&"default"), "%s: no default animation" % id)


func test_sheet_is_cached() -> void:
	var a: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(&"slime")
	var b: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(&"slime")
	assert_true(a == b, "same Sheet object")
	assert_true(_char.setup(&"slime"))
	assert_true(_sprite().sprite_frames == a.frames, "characters share the SpriteFrames")


func test_frame_regions_follow_rows_and_columns() -> void:
	var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(&"player")
	var tex: AtlasTexture = sheet.frames.get_frame_texture(&"walk_right", 1) as AtlasTexture
	# walk starts at column 2; row 2 is "right"; cells are 16x24.
	assert_eq(tex.region, Rect2(48.0, 48.0, 16.0, 24.0))
	tex = sheet.frames.get_frame_texture(&"hurt_up", 0) as AtlasTexture
	assert_eq(tex.region, Rect2(144.0, 72.0, 16.0, 24.0))
	var troll: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(&"forest_troll")
	tex = troll.frames.get_frame_texture(&"attack_b_left", 3) as AtlasTexture
	assert_eq(tex.region, Rect2(13.0 * 32.0, 32.0, 32.0, 32.0))


func test_anchor_puts_feet_on_origin() -> void:
	_char.setup(&"player")
	assert_false(_sprite().centered)
	assert_eq(_sprite().offset, Vector2(-8.0, -24.0),
			"anchor (8, 23) is drawn just above the origin: its bottom-left corner is the feet point")
	_char.setup(&"forest_troll")
	assert_eq(_sprite().offset, Vector2(-16.0, -32.0))
	_char.setup(&"slime")
	assert_eq(_sprite().offset, Vector2(-8.0, -16.0))
	assert_eq(_sprite().position, Vector2.ZERO)
	assert_eq(_sprite().scale, Vector2.ONE)
	assert_eq(_sprite().rotation, 0.0)


func test_facing_selects_rows() -> void:
	_char.setup(&"player")
	assert_eq(_char.current_animation(), &"idle_down")
	for pair: Array in [[Vector2i.LEFT, &"idle_left"], [Vector2i.RIGHT, &"idle_right"],
			[Vector2i.UP, &"idle_up"], [Vector2i.DOWN, &"idle_down"],
			[Vector2i(3, -1), &"idle_right"], [Vector2i(1, -1), &"idle_right"],
			[Vector2i(0, 0), &"idle_right"]]:
		var dir: Vector2i = pair[0]
		_char.set_facing(dir)
		assert_eq(_char.current_animation(), pair[1], "facing %s" % dir)


func test_facing_set_before_setup_is_kept() -> void:
	_char.set_facing(Vector2i.UP)
	_char.set_moving(true)
	_char.setup(&"goblin")
	assert_eq(_char.current_animation(), &"walk_up")


func test_one_row_sheets_ignore_facing() -> void:
	_char.setup(&"slime")
	_char.set_facing(Vector2i.LEFT)
	assert_eq(_char.current_animation(), &"idle")
	_char.set_moving(true)
	assert_eq(_char.current_animation(), &"move")
	_char.setup(&"cave_bat")
	_char.set_moving(false)
	assert_eq(_char.current_animation(), &"fly", "no idle: idles with its move action")


func test_walk_rate_and_speed_scale() -> void:
	_char.setup(&"player")
	_char.set_moving(true)
	assert_eq(_char.current_frame(), 0)
	_step(1.0 / AnimatedCharacter.WALK_FPS * 0.5)
	assert_eq(_char.current_frame(), 0)
	_step(1.0 / AnimatedCharacter.WALK_FPS * 0.5)
	assert_eq(_char.current_frame(), 1, "8 fps: next frame after 0.125 s")
	_char.set_moving(true, 2.0)
	_step(1.0 / AnimatedCharacter.WALK_FPS * 0.5)
	assert_eq(_char.current_frame(), 2, "speed scale 2: twice as fast")
	_char.set_facing(Vector2i.LEFT)
	assert_eq(_char.current_animation(), &"walk_left")
	assert_eq(_char.current_frame(), 2, "turning keeps the cycle's phase")
	_step(1.0 / AnimatedCharacter.WALK_FPS)
	_step(1.0 / AnimatedCharacter.WALK_FPS)
	assert_eq(_char.current_frame(), 2, "wraps around 4 frames")
	_char.set_moving(false)
	assert_eq(_char.current_animation(), &"idle_left")
	assert_eq(_char.current_frame(), 0, "idle starts at its first frame")
	_step(1.0 / AnimatedCharacter.IDLE_FPS)
	assert_eq(_char.current_frame(), 1, "idle at 2 fps")


func test_play_action_spreads_frames_and_returns_to_loop() -> void:
	_char.setup(&"player")
	_char.set_moving(true)
	assert_true(_char.play_action(&"attack", 0.3))
	assert_eq(_char.current_animation(), &"attack_down")
	assert_eq(_char.current_frame(), 0)
	_step(0.11)
	assert_eq(_char.current_frame(), 1)
	_step(0.1)
	assert_eq(_char.current_frame(), 2)
	assert_eq(_finished.size(), 0)
	_step(0.1)
	assert_eq(_char.get_action(), &"")
	assert_eq(_char.current_animation(), &"walk_down", "back to walking")
	assert_eq(_finished, [&"attack"] as Array[StringName])


func test_hurt_is_held_for_its_duration() -> void:
	_char.setup(&"wolf")
	_char.play_action(&"hurt", 0.5)
	_step(0.3)
	assert_eq(_char.current_animation(), &"hurt_down")
	_step(0.3)
	assert_eq(_char.current_animation(), &"idle_down")
	assert_eq(_finished, [&"hurt"] as Array[StringName])


func test_hold_windup_then_strike() -> void:
	_char.setup(&"goblin")
	assert_true(_char.hold_windup(0.4, &"attack", 0.2))
	assert_true(_char.is_winding_up())
	_step(0.2)
	assert_eq(_char.current_animation(), &"attack_down")
	assert_eq(_char.current_frame(), 0, "wind-up pose")
	_step(0.19)
	assert_eq(_char.current_frame(), 0)
	_step(0.02)
	assert_false(_char.is_winding_up())
	assert_eq(_char.current_frame(), 1, "the rest of the attack follows")
	_step(0.1)
	assert_eq(_char.current_frame(), 2)
	_step(0.1)
	assert_eq(_char.get_action(), &"")
	assert_eq(_finished, [&"attack"] as Array[StringName])


func test_troll_has_two_attacks() -> void:
	_char.setup(&"forest_troll")
	assert_true(_char.hold_windup(0.4, &"attack_b"))
	assert_eq(_char.current_animation(), &"attack_b_down")
	assert_true(_char.has_action(&"attack_a"))
	assert_false(_char.has_action(&"attack"))


func test_new_action_replaces_old_and_reports_it() -> void:
	_char.setup(&"skeleton")
	_char.play_action(&"attack", 0.5)
	_step(0.1)
	_char.play_action(&"hurt", 0.2)
	assert_eq(_finished, [&"attack"] as Array[StringName], "replaced action reported")
	assert_eq(_char.current_animation(), &"hurt_down")
	_step(0.25)
	assert_eq(_finished, [&"attack", &"hurt"] as Array[StringName])


func test_stop_action_ends_it_and_reports_once() -> void:
	_char.setup(&"player")
	_char.set_moving(true)
	_char.stop_action()
	assert_eq(_finished.size(), 0, "nothing to stop while looping")
	_char.play_action(&"hurt", 10.0)
	_char.stop_action()
	assert_eq(_char.get_action(), &"")
	assert_eq(_char.current_animation(), &"walk_down", "back to the loop")
	assert_eq(_finished, [&"hurt"] as Array[StringName])
	_char.hold_windup(1.0)
	_char.stop_action()
	assert_false(_char.is_winding_up(), "a wind-up hold ends too")
	_step(2.0)
	assert_eq(_finished, [&"hurt", &"attack"] as Array[StringName], "no second report later")


func test_zero_duration_ends_on_next_frame() -> void:
	_char.setup(&"player")
	_char.play_action(&"attack", 0.0)
	assert_eq(_char.current_animation(), &"attack_down")
	_step(1.0 / 60.0)
	assert_eq(_char.get_action(), &"")
	assert_eq(_finished.size(), 1)


func test_flash_lasts_given_frames_without_touching_texture() -> void:
	_char.setup(&"player")
	var region: Rect2 = (_sprite().sprite_frames.get_frame_texture(&"idle_down", 0) as AtlasTexture).region
	_char.flash()
	assert_true(_char.is_flashing())
	assert_not_null(_sprite().material, "flash material set")
	_step(0.016)
	assert_true(_char.is_flashing(), "second frame still flashing")
	_step(0.016)
	assert_false(_char.is_flashing())
	assert_null(_sprite().material, "material removed so sprites batch again")
	var after: Rect2 = (_sprite().sprite_frames.get_frame_texture(&"idle_down", 0) as AtlasTexture).region
	assert_eq(after, region)
	_char.flash(Color.RED, 5)
	_char.flash(Color.RED, 0)
	assert_false(_char.is_flashing(), "frames <= 0 ends the flash")


func test_set_faded_clamps() -> void:
	_char.setup(&"player")
	_char.set_faded(0.4)
	assert_almost_eq(_char.modulate.a, 0.4)
	_char.set_faded(3.0)
	assert_almost_eq(_char.modulate.a, 1.0)
	_char.set_faded(-1.0)
	assert_almost_eq(_char.modulate.a, 0.0)
