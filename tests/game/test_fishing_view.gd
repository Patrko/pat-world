extends TestCase
## Fishing on the map (SPEC 11.3): the line follows the player's state, the bobber's frames,
## the throw, the bite and the fish that flies to its player.

const FRAME: float = 1.0 / 60.0
const WATER: Vector2i = Vector2i(6, 4)

var _state: GameState = null
var _controller: PlayerController = null
var _player_view: PlayerView = null
var _view: FishingView = null
var _player: PlayerState = null


func before_each() -> void:
	_state = MapFixture.grass_state(12, 12)
	_player = PlayerState.new(1)
	_state.players[1] = _player
	_controller = PlayerController.new()
	_player_view = PlayerView.new()
	_player_view.controller = _controller
	_view = FishingView.new()
	_view.player_view = _player_view
	_view.player_id = 1


func after_each() -> void:
	_view.free()
	_player_view.free()
	_controller.free()


func _frames(seconds: float) -> void:
	for i: int in int(ceilf(seconds / FRAME)):
		_view.update(_state, FRAME)


func _fish(wait: int = 60, bite: int = 0) -> void:
	_player.fishing = true
	_player.fishing_tile = WATER
	_player.fishing_wait_ticks = wait
	_player.fishing_bite_ticks = bite


func _event(type: StringName, data: Dictionary) -> void:
	data["tile"] = WATER
	_view.on_event(GameEvent.new(type, data, 1))


func test_the_line_shows_what_the_state_says_after_loading() -> void:
	_view.update(_state, FRAME)
	assert_false(_view.visible)
	_fish()
	_view.update(_state, FRAME)
	var line: FishingView.Line = _view.line_of(1)
	if not assert_not_null(line):
		return
	assert_true(_view.visible)
	assert_eq(line.water, Vector2(WATER * 16) + Vector2(8, 8))
	assert_true(line.age >= FishingView.CAST_SECONDS, "no throw: it floats already")
	_player.fishing = false
	_view.update(_state, FRAME)
	assert_null(_view.line_of(1))
	assert_false(_view.visible)


func test_a_throw_takes_a_moment() -> void:
	_event(&"fishing_started", {})
	_fish()
	_view.update(_state, FRAME)
	assert_true(_view.line_of(1).age < FishingView.CAST_SECONDS)


func test_the_bite_is_clear() -> void:
	_fish(0, 14)
	_frames(0.1)
	assert_true(_view.line_of(1).biting)
	assert_true(_view.line_of(1).bite_age > 0.0)
	assert_eq(FishingView.bobber_frame(1.0, 0, true), FishingView.FRAME_BITE)
	_player.fishing_bite_ticks = 0
	_player.fishing_wait_ticks = 80
	_frames(0.1)
	assert_false(_view.line_of(1).biting, "it got away")


func test_bobber_floats_and_is_nibbled_at_before_a_bite() -> void:
	assert_eq(FishingView.bobber_frame(0.1, 100, false), 0)
	assert_eq(FishingView.bobber_frame(FishingView.FLOAT_SECONDS + 0.1, 100, false), 1)
	assert_eq(FishingView.bobber_frame(0.1, 6, false), FishingView.FRAME_NIBBLE)


func test_the_fish_flies_to_its_player() -> void:
	_fish()
	_view.update(_state, FRAME)
	_player.fishing = false
	_event(&"fish_caught", {"item": &"golden_fish", "count": 1})
	_event(&"fishing_ended", {"reason": "caught"})
	_view.update(_state, FRAME)
	assert_eq(_view.catch_count(), 1)
	assert_true(_view.visible, "without a line too")
	_frames(FishingView.FISH_SECONDS + 0.1)
	assert_eq(_view.catch_count(), 0)
	assert_false(_view.visible)


func test_pulled_in_without_a_fish_the_bobber_comes_back() -> void:
	_fish()
	_view.update(_state, FRAME)
	_player.fishing = false
	_event(&"fishing_ended", {"reason": "pulled_in"})
	_view.update(_state, FRAME)
	assert_not_null(_view.line_of(1))
	assert_true(_view.line_of(1).reel_left > 0.0)
	_frames(FishingView.REEL_SECONDS + 0.1)
	assert_null(_view.line_of(1))


func test_a_player_who_leaves_takes_the_line_along() -> void:
	_fish()
	_view.update(_state, FRAME)
	_state.players.erase(1)
	_view.update(_state, FRAME)
	assert_null(_view.line_of(1))


func test_ways_through_the_air_are_whole_pixels_and_end_where_they_should() -> void:
	var from: Vector2 = Vector2(3, 5)
	var to: Vector2 = Vector2(40, 21)
	assert_eq(FishingView.arc_point(from, to, 0.0, 20.0), from)
	assert_eq(FishingView.arc_point(from, to, 1.0, 20.0), to)
	var mid: Vector2 = FishingView.arc_point(from, to, 0.5, 20.0)
	assert_eq(mid, mid.round())
	assert_true(mid.y < from.y, "over both ends")
	for facing: Vector2i in FishingView.TIPS:
		assert_true(FishingView.rod_tip(Vector2.ZERO, facing).y < 0.0)


func test_what_stands_over_a_friend_is_above_the_name() -> void:
	var friend: RemotePlayerView = RemotePlayerView.new(2)
	var bare: Vector2 = FishingView.over_head(friend)
	friend.label.set_text("Ben")
	friend.label.set_alpha(1.0)
	friend.label.set_baseline(Vector2(0, -24))
	assert_true(FishingView.over_head(friend).y < bare.y)
	assert_true(FishingView.over_head(friend).y <= -24.0 - 9.0)
	friend.free()
