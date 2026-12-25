extends TestCase
## Names of elites on the screen (NameLayout): never over one another or the HUD, whole lines
## up or hidden, inside the screen, and no flicker.

const VIEW: Rect2 = Rect2(4, 4, 472, 262)
const SIZE: Vector2 = Vector2(70, 11)

var _layout: NameLayout = null


func before_each() -> void:
	_layout = NameLayout.new()


func _name(at: Vector2, distance: float) -> NameLayout.Name:
	var out: NameLayout.Name = NameLayout.Name.new()
	out.box = Rect2(at, SIZE)
	out.distance = distance
	return out


func _place(names: Array[NameLayout.Name], taken: Array[Rect2] = [], delta: float = 0.016) -> void:
	_layout.place(names, VIEW, taken, delta)


func test_names_stack_by_whole_lines_and_the_nearest_wins() -> void:
	var names: Array[NameLayout.Name] = []
	for i: int in 4:
		names.append(_name(Vector2(200 + i, 100), 200.0 - i * 40.0))
	_place(names)
	assert_eq(names[3].spot, Vector2(203, 100), "the nearest stays where it belongs")
	assert_eq(names[2].spot, Vector2(202, 89), "one line up")
	assert_eq(names[1].spot, Vector2(201, 78), "two lines up")
	assert_false(names[0].is_shown, "no room within two lines")


func test_names_stay_on_the_screen_and_off_the_hud() -> void:
	var left: NameLayout.Name = _name(Vector2(-30, 100), 10)
	var right: NameLayout.Name = _name(Vector2(450, 100), 20)
	var top: NameLayout.Name = _name(Vector2(200, -8), 30)
	_place([left, right, top] as Array[NameLayout.Name])
	assert_eq([left.spot, right.spot, top.spot], [Vector2(4, 100), Vector2(406, 100), Vector2(200, 4)])
	var hotbar: Array[Rect2] = [Rect2(160, 238, 200, 28)]
	var low: NameLayout.Name = _name(Vector2(200, 240), 10)
	var lower: NameLayout.Name = _name(Vector2(300, 262), 20)
	_place([low, lower] as Array[NameLayout.Name], hotbar)
	assert_eq(low.spot, Vector2(200, 218), "over the hotbar")
	assert_false(lower.is_shown, "too far down for two lines")


func test_two_equally_near_do_not_flicker() -> void:
	var a: NameLayout.Name = _name(Vector2(200, 100), 60)
	var b: NameLayout.Name = _name(Vector2(210, 100), 60)
	var both: Array[NameLayout.Name] = [a, b]
	_place(both)
	assert_eq([a.line, b.line], [0, 1])
	for i: int in 200:
		a.distance = 60.0 + (5.0 if i % 2 == 0 else -5.0)
		b.distance = 60.0 - (5.0 if i % 2 == 0 else -5.0)
		_place(both)
		assert_eq([a.line, b.line], [0, 1], "frame %d" % i)
	b.distance = 20.0
	for i: int in 20:
		_place(both)
	assert_eq([a.line, b.line], [0, 1], "nearer, but its line is still free: nothing jumps")
	a.box.position.x = 400
	_place(both)
	assert_eq(b.spot, Vector2(210, 89), "it keeps its line")


func test_a_hidden_name_waits_before_it_comes_back() -> void:
	var near: NameLayout.Name = _name(Vector2(200, 100), 10)
	var hidden: NameLayout.Name = _name(Vector2(200, 100), 50)
	var wall: Array[Rect2] = [Rect2(200, 60, 70, 40)]
	var both: Array[NameLayout.Name] = [near, hidden]
	_place(both, wall)
	assert_false(hidden.is_shown)
	hidden.box.position.x = 280
	_place(both, wall)
	assert_false(hidden.is_shown, "not in the next frame")
	_place(both, wall, NameLayout.REST)
	assert_true(hidden.is_shown)
	hidden.box.position.x = 200
	_place(both, wall)
	assert_false(hidden.is_shown)
	hidden.box.position.x = 271
	_place(both, wall, NameLayout.REST)
	assert_false(hidden.is_shown, "only just room: it would go again at once")


func test_a_crowd_that_moves_never_overlaps() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var names: Array[NameLayout.Name] = []
	for i: int in 40:
		names.append(_name(Vector2(rng.randi_range(60, 340), rng.randi_range(30, 220)), 0))
	var hud: Array[Rect2] = [Rect2(4, 4, 75, 40), Rect2(160, 238, 200, 28)]
	for frame: int in 120:
		for n: NameLayout.Name in names:
			n.box.position += Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
			n.distance = n.box.get_center().distance_to(Vector2(240, 135))
		_place(names, hud)
		var seen: Array[Rect2] = hud.duplicate()
		for n: NameLayout.Name in names:
			if not n.is_shown:
				continue
			var rect: Rect2 = Rect2(n.spot, SIZE)
			assert_true(VIEW.encloses(rect), "on the screen")
			for other: Rect2 in seen:
				assert_false(rect.intersects(other), "frame %d: %s over %s" % [frame, rect, other])
			seen.append(rect)
