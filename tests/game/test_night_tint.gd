extends TestCase
## NightTint.color_at() (task 7; Pat World colours, task 23c): the day/night tint as a
## function of the clock. Pure, no rendering.

const EPS: float = 0.0001


func _at(hour: int, minute: int = 0) -> Color:
	return NightTint.color_at(float(ClockState.ticks_at(hour, minute)))


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < EPS and absf(a.g - b.g) < EPS and absf(a.b - b.b) < EPS and absf(a.a - b.a) < EPS


func test_day_is_neutral() -> void:
	for hour: int in [6, 9, 12, 15, 19, 20]:
		assert_true(_same(_at(hour), NightTint.DAY), "%02d:00" % hour)


func test_night_colour_all_night() -> void:
	for hour: int in [21, 23, 0, 3, 5]:
		assert_true(_same(_at(hour), NightTint.NIGHT), "%02d:00" % hour)


func test_dusk_rose_and_dawn_lilac_at_their_middles() -> void:
	assert_true(_same(_at(20, 30), NightTint.DUSK), "20:30")
	assert_true(_same(_at(5, 30), NightTint.DAWN), "05:30")
	var dusk: Color = NightTint.DUSK
	assert_true(dusk.r > dusk.g and dusk.g > dusk.b, "dusk is warm (red over green over blue)")
	assert_true(dusk.g - dusk.b < 0.15, "rose, not orange: blue close to green")
	var dawn: Color = NightTint.DAWN
	assert_true(dawn.b > dawn.r and dawn.r > dawn.g, "dawn is lilac (blue, then red, over green)")
	assert_true(dawn.get_luminance() > NightTint.NIGHT.get_luminance(), "dawn lighter than night")


func test_night_is_blue_violet_and_readable() -> void:
	var night: Color = NightTint.NIGHT
	assert_eq(night.to_html(false), "5464b8", "SPEC 9.2 darkest tint")
	assert_true(night.b > night.g and night.b > night.r, "blue-violet")
	assert_true(night.b - night.r > 0.3, "saturated, not grey")
	assert_true(night.get_luminance() < 0.6, "darker than day")
	assert_true(night.get_luminance() > 0.38, "still readable without lights")
	assert_true(_same(NightTint.DAY, Color.WHITE), "white by day")


func test_night_is_the_darkest_tint_of_the_day() -> void:
	var lowest: float = INF
	for t: int in range(0, ClockState.TICKS_PER_DAY, 10):
		lowest = minf(lowest, NightTint.color_at(float(t)).get_luminance())
	assert_almost_eq(lowest, NightTint.NIGHT.get_luminance(), 0.0001)


func test_smooth_over_the_whole_day() -> void:
	# Quarter-tick samples (as tick_in_day + tick_fraction gives), across the wrap.
	var steps: int = ClockState.TICKS_PER_DAY * 4
	var previous: Color = NightTint.color_at(-0.25)
	var worst: float = 0.0
	for i: int in steps + 1:
		var c: Color = NightTint.color_at(float(i) * 0.25)
		worst = maxf(worst, maxf(absf(c.r - previous.r), maxf(absf(c.g - previous.g), absf(c.b - previous.b))))
		previous = c
	assert_true(worst < 0.002, "largest change per quarter tick %f (no steps at phase boundaries)" % worst)


func test_fraction_between_ticks_moves_continuously() -> void:
	var t: float = float(ClockState.ticks_at(20, 10))
	var a: Color = NightTint.color_at(t)
	var mid: Color = NightTint.color_at(t + 0.5)
	var b: Color = NightTint.color_at(t + 1.0)
	assert_true(mid.b < a.b and mid.b > b.b, "blue falls through the fraction while dusk warms")


func test_wraps_around_the_day() -> void:
	var day: float = float(ClockState.TICKS_PER_DAY)
	assert_true(_same(NightTint.color_at(-1.0), NightTint.color_at(day - 1.0)))
	assert_true(_same(NightTint.color_at(day + 10.0), NightTint.color_at(10.0)))


func test_keyframes_follow_the_clock_phases() -> void:
	var keys: Array[Array] = NightTint.keyframes()
	assert_eq(keys[0][0], float(ClockState.ticks_at(ClockState.DAWN_HOUR)))
	assert_eq(keys[keys.size() - 1][0], float(ClockState.TICKS_PER_DAY))
	for i: int in range(1, keys.size()):
		var a: float = keys[i - 1][0]
		var b: float = keys[i][0]
		assert_true(b >= a, "ascending at %d" % i)
	assert_eq(ClockState.phase_at(ClockState.ticks_at(20, 30)), ClockState.PHASE_DUSK, "dusk keyframe sits in dusk")
	assert_eq(ClockState.phase_at(ClockState.ticks_at(5, 30)), ClockState.PHASE_DAWN, "dawn keyframe sits in dawn")
