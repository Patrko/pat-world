extends TestCase
## Not run by run_tests.gd itself: see test_coop_scene.gd and run_scene_cases.gd.
## The HUD in a real scene tree: the level-up message and the messages at the player's head.

const SCREEN: Vector2i = Vector2i(480, 270)


## Overlaps of the level-up toast with the messages, and of the messages with each other.
func _overlaps(hud: Hud, numbers: DamageNumbers) -> int:
	var out: int = 0
	var seen: Array[Rect2] = [hud.level_toast.get_rect()]
	for rect: Rect2 in numbers.live_rects():
		var here: Rect2 = hud.get_viewport().get_canvas_transform() * rect
		for other: Rect2 in seen:
			out += int(other.grow(-0.1).intersects(here))
		seen.append(here)
	return out


func test_level_toast_and_item_messages_keep_apart() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var canvas: Transform2D = root.canvas_transform
	for big: bool in [false, true]:
		AccessOptions.big_messages = big
		for zoom: float in [1.0, 1.5, 2.0]:
			for toast_first: bool in [false, true]:
				var what: String = "big %s, zoom %s, toast first %s" % [big, zoom, toast_first]
				root.canvas_transform = Transform2D(0.0, Vector2(zoom, zoom), 0.0, Vector2(SCREEN) / 2.0)
				var numbers: DamageNumbers = DamageNumbers.new()
				var hud: Hud = Hud.create()
				root.add_child(hud)
				hud.set_process(false)
				hud.numbers = numbers
				hud.hotbar.position = Vector2(160, 238)
				if toast_first:
					hud.level_toast.add_level_up(6, 3)
					hud.level_toast.add_skill("Spin Slash")
					hud._layout_toasts(SCREEN)
				var place: Vector2 = hud.level_toast.position
				for text: String in ["+3 Wood", "+2 Stone", "+8 XP"]:
					numbers.add_message(text, Vector2(0, -20), 1.0, 10.0)
				var start: Array[Rect2] = numbers.live_rects()
				hud.level_toast.add_level_up(6, 3)
				hud.level_toast.add_skill("Spin Slash")
				hud._layout_toasts(SCREEN)
				if toast_first:
					assert_eq(hud.level_toast.position, place, "the toast stays: " + what)
				else:
					assert_eq(numbers.live_rects(), start, "the messages stay: " + what)
					place = hud.level_toast.position
				# Time goes on and the camera moves, the messages with the world.
				for i: int in 30:
					assert_eq(_overlaps(hud, numbers), 0, "%s, frame %d" % [what, i])
					numbers.advance(0.03)
					root.canvas_transform.origin.y += -5.0 if i < 15 else 5.0
					hud._layout_toasts(SCREEN)
					assert_eq(hud.level_toast.position, place, "no jumping: " + what)
				hud.free()
				numbers.free()
	AccessOptions.big_messages = false
	root.canvas_transform = canvas
