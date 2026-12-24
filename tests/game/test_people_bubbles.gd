extends TestCase
## Remarks and emotes over the NPCs (SPEC 11.8): their place on the screen, how long they
## stay, who sees them, and the houses of sleeping NPCs and the way in and out.

const SCREEN: Vector2i = Vector2i(480, 270)
const FRAME: float = 0.05

var _fx: NpcFixture
var _views: NpcsView
var _bubbles: PeopleBubbles


func before_each() -> void:
	AccessOptions.big_messages = false
	_fx = NpcFixture.new()
	_fx.freeze_npcs()
	_views = NpcsView.new()
	_views.sync(_fx.state)
	_bubbles = PeopleBubbles.new()
	_bubbles.npcs_view = _views


func after_each() -> void:
	AccessOptions.big_messages = false
	_bubbles.free()
	_views.free()


## Frames of `seconds`, with the camera on the Hermit.
func _run(seconds: float, taken: Array[Rect2i] = []) -> void:
	var hermit: NpcView = _views.view_of(_fx.npc(&"hermit").id)
	var to_screen: Transform2D = Transform2D(0.0, Vector2(240, 135) - hermit.position)
	for i: int in ceili(seconds / FRAME):
		_bubbles.update_bubbles(FRAME, SCREEN, taken.duplicate(), to_screen)


func test_a_bubble_is_always_whole_on_the_screen_and_clear_of_the_rest() -> void:
	var hud: Array[Rect2i] = [Rect2i(4, 4, 70, 34), Rect2i(400, 4, 76, 70), Rect2i(160, 240, 210, 26)]
	var placed: int = 0
	var asked: int = 0
	for y: int in range(0, SCREEN.y, 9):
		for x: int in range(0, SCREEN.x, 13):
			for size: Vector2i in [Vector2i(16, 12), Vector2i(120, 17), Vector2i(162, 35), Vector2i(320, 60)]:
				asked += 1
				var rect: Rect2i = BubbleLayout.place(Vector2i(x, y), size, SCREEN, hud)
				if not rect.has_area():
					continue
				placed += 1
				assert_true(Rect2i(Vector2i.ZERO, SCREEN).encloses(rect), "%s at %d,%d" % [size, x, y])
				assert_false(rect.has_point(Vector2i(x, y)), "never over the NPC's head")
				for other: Rect2i in hud:
					assert_false(rect.intersects(other), "%s at %d,%d is over the HUD" % [size, x, y])
	assert_true(placed > asked * 0.7, "nearly everywhere there is room: %d of %d" % [placed, asked])
	assert_false(BubbleLayout.place(Vector2i(-5, 90), Vector2i(20, 12), SCREEN, []).has_area(), "its NPC is off the screen")


func test_bubbles_never_overlap_each_other() -> void:
	var taken: Array[Rect2i] = []
	for i: int in 5:
		var rect: Rect2i = BubbleLayout.place(Vector2i(200 + i * 14, 140 + i * 5), Vector2i(110, 26), SCREEN, taken)
		if not rect.has_area():
			continue
		for other: Rect2i in taken:
			assert_false(rect.intersects(other))
		taken.append(rect)
	assert_true(taken.size() >= 3, "three people in a row can speak: %d" % taken.size())


func test_a_bubble_keeps_its_place_while_it_is_free() -> void:
	var size: Vector2i = Vector2i(120, 26)
	var first: Rect2i = BubbleLayout.place(Vector2i(30, 100), size, SCREEN, [])
	var last: Rect2i = Rect2i(first.position - Vector2i(30, 100), size)
	assert_eq(BubbleLayout.place(Vector2i(40, 100), size, SCREEN, [], last).position, first.position + Vector2i(10, 0),
			"walks along with its NPC")


func test_tail_points_at_the_head() -> void:
	var size: Vector2i = Vector2i(120, 26)
	var middle: Rect2i = BubbleLayout.place(Vector2i(240, 135), size, SCREEN, [])
	assert_eq(BubbleLayout.tail_x(middle, Vector2i(240, 135)), 60)
	assert_eq(middle.end.y + BubbleLayout.TAIL, 135, "right above")
	var edge: Rect2i = BubbleLayout.place(Vector2i(20, 135), size, SCREEN, [])
	assert_eq(BubbleLayout.tail_x(edge, Vector2i(20, 135)), 20 - BubbleLayout.MARGIN)
	var beside: Rect2i = BubbleLayout.place(Vector2i(240, 10), size, SCREEN, [])
	assert_true(beside.has_area() and beside.position.x > 240, "no room above: beside it")
	assert_eq(BubbleLayout.tail_x(beside, Vector2i(240, 10)), -1)


func test_every_remark_fits_in_three_lines() -> void:
	for big: bool in [false, true]:
		AccessOptions.big_messages = big
		for npc_id: StringName in ContentDB.npc_ids():
			for line: Dictionary in ContentDB.bark(npc_id).lines:
				var text: String = DialogueDef.text_of(line)
				var bubble: SpeechBubble = SpeechBubble.new(1, text)
				assert_true(bubble.lines.size() <= BubbleLayout.MAX_LINES, "%s: %s" % [npc_id, text])
				assert_eq(" ".join(bubble.lines), text, "every word")
				assert_true(bubble.box_size().x <= SCREEN.x / (1.4 if big else 2.5), text)
				assert_true(bubble.left >= 4.0 and bubble.left <= 6.0)
				bubble.free()


func test_only_the_players_own_remarks() -> void:
	var hermit: int = _fx.npc(&"hermit").id
	var bark: StringName = DialogueDef.node_id_of(ContentDB.bark(&"hermit").lines[0])
	_bubbles.on_bark(2, hermit, &"hermit", bark)
	assert_null(_bubbles.speech_of(hermit), "a friend's")
	_bubbles.on_bark(1, hermit, &"hermit", bark)
	assert_not_null(_bubbles.speech_of(hermit))
	_bubbles.on_emote(2, hermit, &"wave")
	assert_null(_bubbles.emote_of(hermit), "waves to a friend")
	_bubbles.on_emote(0, hermit, &"alarm")
	assert_not_null(_bubbles.emote_of(hermit), "for everybody")


func test_a_remark_waits_for_the_emote_and_stays_long_enough() -> void:
	var hermit: int = _fx.npc(&"hermit").id
	_bubbles.on_emote(1, hermit, &"wave")
	_bubbles.say(hermit, "Hello there!")
	_run(0.5)
	assert_true(_bubbles.emote_of(hermit).visible)
	assert_false(_bubbles.speech_of(hermit).visible)
	assert_true(_views.view_of(hermit).speaking, "no name under a bubble")
	_run(EmoteBubble.SECONDS)
	assert_null(_bubbles.emote_of(hermit))
	assert_true(_bubbles.speech_of(hermit).visible)
	_run(3.0)
	assert_not_null(_bubbles.speech_of(hermit), "at least four seconds")
	_run(1.3)
	assert_null(_bubbles.speech_of(hermit))
	_run(0.1)
	assert_false(_views.view_of(hermit).speaking)


func test_talking_to_somebody_ends_the_remark() -> void:
	var hermit: int = _fx.npc(&"hermit").id
	_bubbles.say(hermit, "Hello there!")
	_run(0.2)
	_views.view_of(hermit).set_dialogue(true)
	_run(0.1)
	assert_null(_bubbles.speech_of(hermit))


func test_every_emote_has_a_picture() -> void:
	for emote: StringName in Npcs.EMOTES:
		assert_true(EmoteBubble.PICTURES.has(emote), emote)
		assert_not_null(UiAssets.emote(EmoteBubble.PICTURES[emote]))
	assert_true(EmoteBubble.pop_offset(0.0) > 0 and EmoteBubble.pop_offset(0.15) < 0, "comes up a little too high")
	assert_eq(EmoteBubble.pop_offset(1.0), 0)


func test_a_ready_job_shows_over_the_head() -> void:
	assert_eq(NpcRules.quest_action_kind([{"type": DialogueDef.ACTION_TURN_IN_JOB}]), NpcRules.BUBBLE_TURN_IN)
	assert_eq(NpcRules.quest_action_kind([{"type": DialogueDef.ACTION_TAKE_JOB}]), NpcRules.BUBBLE_NONE,
			"a new job every day is nothing special")


func test_only_who_sleeps_has_z_at_the_door() -> void:
	var npc: NpcState = _fx.state.npcs[&"hermit"]
	_fx.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	assert_false(SleepingHouses.is_asleep(_fx.state, &"hermit"))
	npc.inside = true
	assert_false(SleepingHouses.is_asleep(_fx.state, &"hermit"), "by day it only hides")
	_fx.state.clock.tick_in_day = ClockState.ticks_at(1, 0)
	assert_true(SleepingHouses.is_asleep(_fx.state, &"hermit"))
	var houses: SleepingHouses = SleepingHouses.new()
	houses.update_houses(_fx.state, 0.1)
	assert_eq(houses.get_child_count(), 1)
	assert_eq((houses.get_child(0) as Node2D).position, Vector2(11 * 16 + 8, 9 * 16), "the hermit's door")
	npc.inside = false
	houses.update_houses(_fx.state, 0.1)
	assert_false((houses.get_child(0).get_child(0) as Node2D).visible)
	houses.free()


func test_a_step_and_a_fade_at_the_door() -> void:
	var hermit: int = _fx.npc(&"hermit").id
	var view: NpcView = _views.view_of(hermit)
	view.come_out(NpcView.DOOR_STEP_PX)
	view.update_visual(0.0)
	assert_eq(view.visual.position.y, -float(NpcView.DOOR_STEP_PX), "still at the door")
	view.update_visual(1.0)
	view.update_visual(0.0)
	assert_eq(int(view.shadow.position.y), 0)
	assert_almost_eq(view.visual.modulate.a, 1.0)
	_views.on_went_inside(&"hermit", hermit, Vector2.ZERO)
	assert_null(_views.view_of(hermit))
	assert_true(view.is_leaving(), "fades out at the door")
	view.update_visual(0.25)
	assert_true(view.visual.modulate.a < 1.0 and view.shadow.position.y < 0.0)
