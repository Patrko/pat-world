extends TestCase
## A player on a horse (SPEC 11.3): where the rider sits in every direction and frame, the
## hidden legs, the jump on and off, and the view of a loaded rider.

const FRAME: float = 1.0 / 60.0
const SHEET: StringName = &"horse_saddled"
const FACINGS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]

var _controller: PlayerController = null
var _view: PlayerView = null
var _player: PlayerState = null


func before_each() -> void:
	_controller = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = _controller
	_player = PlayerState.new(1)
	_controller.previous = Vector2(100, 100)
	_controller.predicted = Vector2(100, 100)
	_controller.facing = Vector2i.DOWN


func after_each() -> void:
	_view.free()
	_controller.free()


func _frame() -> void:
	_view._update(FRAME, 1.0, _player)


func test_the_sheet_says_where_to_sit_in_every_frame() -> void:
	var saddle: MountRig.Saddle = MountRig.saddle_of(SHEET)
	assert_true(saddle.hidden_rows > 0)
	assert_not_null(saddle.over)
	for facing: Vector2i in FACINGS:
		var seat: Vector2 = MountRig.seat(SHEET, facing, 0)
		assert_ne(seat, Vector2.ZERO)
		assert_true(seat.y < -4.0, "over the ground facing %s" % facing)
		assert_eq(seat, seat.round())
		assert_true(MountRig.seat(SHEET, facing, 99).is_finite(), "no frame without a seat")
	assert_eq(MountRig.seat(&"cow", Vector2i.LEFT, 0), MountRig.FALLBACK_SEAT)


func test_a_loaded_rider_sits_at_once_in_all_directions() -> void:
	_player.mount = 7
	for facing: Vector2i in FACINGS:
		_controller.facing = facing
		_frame()
		assert_true(_view.ride.is_riding())
		assert_false(_view.ride.is_hopping(), "no jump without its event")
		var column: int = _view.ride.mount.current_cell().x
		assert_eq(_view.visual.position, MountRig.seat(SHEET, facing, column))
		assert_eq(_view.ride.mount.get_facing(), facing)
		assert_eq(_view.visual.get_facing(), facing)
		assert_true(_view.ride.over.visible)
		assert_true(_view.ride.mount.get_index() < _view.visual.get_index())
		assert_true(_view.visual.get_index() < _view.ride.over.get_index(), "horse, rider, saddle front")
	assert_true(_view.head_height() > _view.visual.art_height(), "the name goes above the rider")


func test_the_legs_are_hidden_behind_the_saddle() -> void:
	var whole: Vector2 = _view.visual.current_texture().get_size()
	_player.mount = 7
	_frame()
	assert_eq(_view.visual.current_texture().get_size().y, whole.y - float(MountRig.saddle_of(SHEET).hidden_rows))
	_player.mount = 0
	_frame()
	assert_eq(_view.visual.current_texture().get_size(), whole)


func test_walking_moves_the_horse_and_not_the_players_legs() -> void:
	_player.mount = 7
	_controller.facing = Vector2i.RIGHT
	_controller.predicted = Vector2(106, 100)
	_frame()
	assert_eq(_view.ride.mount.current_animation(), &"walk_right")
	assert_eq(_view.visual.current_animation(), &"idle_right")
	_controller.predicted = _controller.previous
	_frame()
	assert_eq(_view.ride.mount.current_animation(), &"idle_right")


func test_getting_on_and_off_is_a_short_jump() -> void:
	_frame()
	_view.note_mount_from(Vector2(112, 100))
	_view._on_event(GameEvent.new(&"mounted", {"entity_id": 7}, 1))
	_player.mount = 7
	_frame()
	assert_true(_view.ride.is_hopping())
	var top: float = 0.0
	for i: int in 30:
		_frame()
		top = minf(top, _view.visual.position.y)
	var seat: Vector2 = MountRig.seat(SHEET, Vector2i.DOWN, _view.ride.mount.current_cell().x)
	assert_false(_view.ride.is_hopping())
	assert_true(top < seat.y, "over the saddle first")
	assert_eq(_view.visual.position, seat)
	assert_eq(_view.ride.mount.position, Vector2.ZERO)
	_view._on_event(GameEvent.new(&"dismounted", {"entity_id": 7, "reason": ""}, 1))
	_player.mount = 0
	_frame()
	assert_false(_view.ride.is_riding())
	assert_false(_view.ride.mount.visible, "its own view draws the horse again")
	assert_true(_view.ride.is_hopping())
	for i: int in 30:
		_frame()
	assert_eq(_view.visual.position, Vector2.ZERO)


func test_the_walk_of_the_horse_follows_its_speed() -> void:
	assert_true(MountRig.walk_scale(8.0) > MountRig.walk_scale(4.0))
	assert_eq(MountRig.walk_scale(0.01), MountRig.MIN_WALK)
	assert_eq(MountRig.walk_scale(100.0), MountRig.MAX_WALK)
