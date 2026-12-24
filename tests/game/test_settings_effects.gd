extends TestCase
## What the settings of SPEC 11.9 do in the views: sprint hold or toggle, screen shake
## strength, damage numbers off, text speed, less flashing, bigger messages and the shapes
## of the colour-blind markers. The autosave time: test_game_server_save.gd.

const NONE: int = SprintDodgeInput.Result.NONE
const SPRINT: int = SprintDodgeInput.Result.SPRINT
const DODGE: int = SprintDodgeInput.Result.DODGE


func after_each() -> void:
	GameSettings.apply()


## Feeds `ticks` ticks and returns the last result.
static func _hold(input: SprintDodgeInput, down: bool, ticks: int, move: Vector2i = Vector2i.RIGHT) -> int:
	var result: int = NONE
	for i: int in ticks:
		result = input.step(down, move)
	return result


func test_sprint_toggle_keeps_going_until_the_next_hold() -> void:
	var input: SprintDodgeInput = SprintDodgeInput.new()
	input.toggle = true
	assert_eq(_hold(input, true, SprintDodgeInput.TAP_TICKS), NONE, "a tap is still a tap")
	assert_eq(_hold(input, true, 1), SPRINT)
	assert_eq(_hold(input, false, 40), SPRINT, "the key is up")
	assert_true(input.is_sprint_held())
	_hold(input, true, 2)
	assert_eq(_hold(input, false, 1), DODGE, "a tap dodges in between")
	assert_eq(_hold(input, false, 1), SPRINT, "and the sprint goes on")
	assert_eq(_hold(input, true, SprintDodgeInput.TAP_TICKS + 1), NONE, "the next hold ends it")
	assert_eq(_hold(input, true, 5), NONE, "for as long as it lasts")
	assert_eq(_hold(input, false, 1), NONE)
	assert_false(input.is_sprint_held())


func test_sprint_toggle_ends_when_the_player_stops() -> void:
	var input: SprintDodgeInput = SprintDodgeInput.new()
	input.toggle = true
	_hold(input, true, SprintDodgeInput.TAP_TICKS + 1)
	assert_eq(_hold(input, false, SprintDodgeInput.STOP_TICKS - 1, Vector2i.ZERO), SPRINT, "changing direction")
	assert_eq(_hold(input, false, 1), SPRINT)
	assert_eq(_hold(input, false, SprintDodgeInput.STOP_TICKS, Vector2i.ZERO), NONE)
	assert_eq(_hold(input, false, 3), NONE, "walking again")
	_hold(input, true, SprintDodgeInput.TAP_TICKS + 1)
	input.toggle = false
	assert_eq(_hold(input, false, 1), NONE, "switched to hold while sprinting")


func test_screen_shake_strength() -> void:
	for strength: float in [1.0, 0.5, 0.1]:
		var shake: ScreenShake = ScreenShake.new()
		shake.strength = strength
		shake.start(4, 0.3)
		assert_true(shake.is_active(), "strength %s" % strength)
		var widest: float = 0.0
		while shake.is_active():
			var offset: Vector2 = shake.advance(1.0 / 60.0)
			assert_eq(offset, offset.round(), "whole pixels")
			widest = maxf(widest, maxf(absf(offset.x), absf(offset.y)))
		assert_true(widest <= ceilf(4.0 * strength) and widest >= 1.0, "%s: up to %s px" % [strength, widest])
	var none: ScreenShake = ScreenShake.new()
	none.strength = 0.0
	none.start(4, 0.3)
	assert_false(none.is_active(), "0 %: no shake")


func test_damage_numbers_off_hides_only_the_damage() -> void:
	var numbers: DamageNumbers = DamageNumbers.new()
	numbers.show_damage = false
	assert_null(numbers.add_damage(12, true, Vector2(10, 10)))
	numbers.show_damage = true
	assert_not_null(numbers.add_damage(12, true, Vector2(10, 10)))
	numbers.free()


func test_text_speed() -> void:
	var s: SettingsModel = SettingsModel.new()
	var shown: Array[int] = []
	for speed: StringName in SettingsModel.TEXT_SPEEDS:
		s.text_speed = speed
		shown.append(DialogueModel.revealed_count(300, 1.0, s.text_chars_per_second()))
	assert_eq(shown, [36, 90, 225, 300] as Array[int], "letters after a second")
	assert_eq(DialogueModel.revealed_count(100, 0.0, s.text_chars_per_second()), 100, "instant: all at once")


func test_reduce_flashing_makes_a_hit_flash_faint() -> void:
	var character: AnimatedCharacter = AnimatedCharacter.new()
	AccessOptions.reduce_flashing = true
	character.flash(Color.WHITE)
	assert_almost_eq(_flash_strength(character), AnimatedCharacter.CALM_FLASH)
	AccessOptions.reduce_flashing = false
	character.flash(Color.WHITE)
	assert_almost_eq(_flash_strength(character), 1.0)
	character.free()


static func _flash_strength(character: AnimatedCharacter) -> float:
	var material: ShaderMaterial = character.get("_flash_material")
	return (material.get_shader_parameter(&"flash_color") as Color).a


func test_big_messages_are_twice_as_big_and_fit_the_screen() -> void:
	var label: Label = Label.new()
	var text: String = "The Hermit wants to thank you: return to him before the next night falls"
	AccessOptions.big_messages = true
	AccessOptions.show_message(label, text)
	assert_eq(label.get_theme_font_size(&"font_size"), 2 * TextWrap.theme_font_size())
	assert_true(label.text.contains("\n"), "more lines")
	assert_eq(label.text.replace("\n", " "), text, "no word lost")
	for line: String in label.text.split("\n"):
		assert_true(TextWrap.theme_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
				AccessOptions.message_font_size()).x <= AccessOptions.BIG_LINE_WIDTH, line)
	AccessOptions.big_messages = false
	AccessOptions.show_message(label, text)
	assert_eq(label.text, text)
	assert_false(label.has_theme_font_size_override(&"font_size"))
	label.free()


## Every friend, quest mark and building spot can be told apart in grey.
func test_colour_blind_shapes_differ_in_grey() -> void:
	var keys: Array[StringName] = [&"quest_offer", &"quest_turn_in", &"spot_free", &"spot_blocked"]
	for i: int in 4:
		keys.append(PlayerLook.marker(i))
	var looks: Dictionary[String, StringName] = {}
	for key: StringName in keys:
		if not assert_true(UiAssets.has_shape_marker(key), "shape %s" % key):
			continue
		var grey: String = _grey(UiAssets.shape_marker(key))
		assert_false(looks.has(grey), "%s looks like %s" % [key, looks.get(grey, &"")])
		looks[grey] = key
	AccessOptions.colour_blind_markers = true
	assert_eq(UiAssets.map_marker(PlayerLook.marker(1)), UiAssets.shape_marker(PlayerLook.marker(1)))
	AccessOptions.colour_blind_markers = false
	assert_ne(UiAssets.map_marker(PlayerLook.marker(1)), UiAssets.shape_marker(PlayerLook.marker(1)))


## The empty, dark, middle and light pixels of a marker as text: how it looks in grey.
static func _grey(texture: AtlasTexture) -> String:
	var image: Image = texture.get_image()
	var out: String = ""
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			out += "." if pixel.a < 0.5 else str(roundi(pixel.get_luminance() * 2.0))
	return out
