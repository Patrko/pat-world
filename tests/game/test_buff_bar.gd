extends TestCase
## The buff bar under the HUD's bars (SPEC 11.3, 11.7): the list of effects and the ring,
## the soft pulse at the end and the tip.

const TPS: int = ClockState.TICKS_PER_SECOND
const HINTS: String = "user://test_buff_bar_hints.cfg"

var _fx: NpcFixture
var _list: EffectList


func before_each() -> void:
	AccessOptions.reduce_flashing = false
	HintStore.path = HINTS
	DirAccess.remove_absolute(HINTS)
	_fx = NpcFixture.new()
	_list = EffectList.new()


func after_each() -> void:
	AccessOptions.reduce_flashing = false
	DirAccess.remove_absolute(HINTS)
	HintStore.path = "user://hints.cfg"


## An effect as show_effects() takes it.
static func _effect(id: StringName, seconds: int, fraction: float = 0.5, good: bool = true) -> Dictionary:
	return {"id": id, "icon": UiAssets.effect_icon(&"speed"), "name": "Speed", "text": "You walk faster.",
			"fraction": fraction, "seconds": seconds, "good": good}


func test_buffs_with_the_time_they_have_left() -> void:
	assert_eq(_list.update(_fx.state, _fx.player), [] as Array[Dictionary])
	Buffs.give(_fx.player, &"speed", 100 * TPS)
	var speed: Dictionary = _list.update(_fx.state, _fx.player)[0]
	assert_eq(speed["name"], "Speed")
	assert_false(str(speed["text"]).is_empty(), "says what it does")
	assert_not_null(speed["icon"])
	assert_eq(speed["seconds"], 100)
	assert_true(speed["good"])
	_fx.player.buffs[&"speed"] = 50 * TPS
	var half: float = _list.update(_fx.state, _fx.player)[0]["fraction"]
	assert_true(half < float(speed["fraction"]), "shrinks")
	_fx.player.buffs.erase(&"speed")
	assert_true(_list.update(_fx.state, _fx.player).is_empty())


func test_ring_of_a_loaded_buff_knows_how_long_food_lasts() -> void:
	var meal: ItemDef = null
	for item_id: StringName in ContentDB.item_ids():
		if not ContentDB.item(item_id).buff.is_empty():
			meal = ContentDB.item(item_id)
	assert_not_null(meal)
	@warning_ignore("integer_division")
	_fx.player.buffs[meal.buff] = meal.buff_ticks / 4
	assert_true(_list.update(_fx.state, _fx.player)[0]["fraction"] < 0.35, "not a full ring")


func test_every_status_effect_has_words_and_a_picture() -> void:
	for item_id: StringName in ContentDB.item_ids():
		var id: StringName = ContentDB.item(item_id).buff
		if not id.is_empty():
			assert_not_null(UiAssets.effect_icon(ContentDB.buff(id).icon), "picture of %s" % id)
			assert_false(ContentDB.buff(id).description.is_empty(), "words for %s" % id)
	for id: StringName in EffectList.STATUS:
		assert_not_null(UiAssets.effect_icon(id), id)
		assert_true(String(EffectList.STATUS[id][1]).ends_with("."))


func test_status_effects_and_the_heat_of_the_simulation() -> void:
	for id: StringName in StatusEffects.IDS:
		assert_true(EffectList.STATUS.has(id), "words for %s" % id)
	StatusEffects.apply(_fx.player, StatusEffects.POISONED, 10 * TPS)
	var poisoned: Dictionary = _list.update(_fx.state, _fx.player)[0]
	assert_eq(poisoned["name"], "Poisoned")
	assert_eq(poisoned["seconds"], 10)
	assert_eq(poisoned["fraction"], 1.0)
	assert_false(poisoned["good"])
	StatusEffects.clear(_fx.player)
	assert_true(_list.update(_fx.state, _fx.player).is_empty(), "grass is not hot")
	var map: WorldMap = _fx.state.world.map
	_fx.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	map.terrain.fill(Terrain.ASH)
	var hot: Array[Dictionary] = _list.update(_fx.state, _fx.player)
	assert_eq(hot.size(), 1)
	assert_eq(hot[0]["id"], EffectList.HOT)
	assert_eq(hot[0]["seconds"], -1)


func test_the_ring_empties_clockwise() -> void:
	var ring: Array[Vector2i] = BuffBar.ring()
	assert_eq(ring[0], Vector2i(8, 0), "from the top middle")
	assert_eq(ring[7], Vector2i(15, 1), "to the right")
	var seen: Dictionary[Vector2i, bool] = {}
	for pixel: Vector2i in ring:
		assert_false(seen.has(pixel))
		seen[pixel] = true
	assert_eq(BuffBar.ring_pixels(1.0), ring.size())
	assert_eq(BuffBar.ring_pixels(0.5), ring.size() / 2)
	assert_eq(BuffBar.ring_pixels(0.001), 1, "something shows until the end")
	assert_eq(BuffBar.ring_pixels(0.0), 0)


func test_soft_pulse_only_at_the_end_and_never_with_reduced_flashing() -> void:
	assert_eq(BuffBar.icon_alpha(30, 0.5), 1.0)
	assert_eq(BuffBar.icon_alpha(-1, 0.5), 1.0, "without an end")
	assert_almost_eq(BuffBar.icon_alpha(9, 0.5), BuffBar.PULSE_ALPHA)
	assert_eq(BuffBar.icon_alpha(9, 0.0), 1.0)
	AccessOptions.reduce_flashing = true
	assert_eq(BuffBar.icon_alpha(9, 0.5), 1.0)


func test_time_in_words() -> void:
	assert_eq(BuffBar.time_text(9), "9 s")
	assert_eq(BuffBar.time_text(185), "3:05")
	assert_eq(BuffBar.time_text(-1), "")


func test_tip_under_the_mouse_and_when_one_begins() -> void:
	var bar: BuffBar = BuffBar.new()
	bar.show_effects([_effect(&"a", 100)])
	assert_true(bar.visible)
	assert_false(bar.tip.visible, "one that was already running says nothing")
	bar.show_effects([_effect(&"a", 100), _effect(&"b", 20)])
	assert_true(bar.tip.visible, "a new one tells its name")
	assert_eq(bar.tip_title.text, "Speed  20 s")
	bar._process(BuffBar.ANNOUNCE_SECONDS + 0.1)
	bar.show_effects([_effect(&"a", 98), _effect(&"b", 18)])
	assert_false(bar.tip.visible)
	assert_eq(bar.effect_at(Vector2(20, 5)), 1)
	assert_eq(bar.effect_at(Vector2(16.5, 5)), -1, "between them")
	bar.hover(0)
	assert_eq(bar.tip_title.text, "Speed  1:38")
	assert_eq(bar.tip_text.text, "You walk faster.")
	bar.hover(-1)
	assert_false(bar.tip.visible)
	bar.show_effects([])
	assert_false(bar.visible)
	bar.free()


func test_an_effect_explains_itself_only_the_first_time() -> void:
	var bar: BuffBar = BuffBar.new()
	bar.start("a world_1")
	bar.show_effects([])
	bar.show_effects([_effect(&"burning", 2, 1.0, false)])
	assert_true(bar.tip.visible, "the first time")
	bar.show_effects([])
	assert_true(bar.visible and bar.tip.visible, "long enough to read, also when it is over")
	assert_eq(bar.tip_title.text, "Speed", "without a time then")
	bar._process(BuffBar.ANNOUNCE_SECONDS + 0.1)
	bar.show_effects([])
	assert_false(bar.visible or bar.tip.visible)
	bar.show_effects([_effect(&"burning", 2, 1.0, false)])
	assert_false(bar.tip.visible, "never again")
	bar.show_effects([_effect(&"burning", 2, 1.0, false), _effect(&"wet", 9), _effect(&"luck", 9)])
	assert_true(bar.tip.visible, "but another one does")
	bar._process(BuffBar.ANNOUNCE_SECONDS + 0.1)
	bar.show_effects([])
	assert_true(bar.tip.visible, "one after the other")
	bar.free()
	var later: BuffBar = BuffBar.new()
	later.start("a world_1")
	later.show_effects([])
	later.show_effects([_effect(&"burning", 2), _effect(&"wet", 9)])
	assert_false(later.tip.visible, "still known when the world is opened again")
	later.start("another_1")
	later.show_effects([_effect(&"burning", 2)])
	assert_true(later.tip.visible, "new in a new world")
	later.show_effects([_effect(&"burning", 2), _effect(EffectList.HOT, -1)])
	later._process(BuffBar.ANNOUNCE_SECONDS + 0.1)
	later.show_effects([_effect(EffectList.HOT, -1)])
	assert_false(later.tip.visible, "the heat has a hint of its own")
	later.free()
	assert_true(HintStore.load_seen("a world_1").is_empty(), "no hint of the guide")


func test_many_effects_take_a_second_row() -> void:
	assert_eq(BuffBar.bar_size(1), Vector2i(16, 16))
	assert_eq(BuffBar.bar_size(6), Vector2i(106, 16))
	assert_eq(BuffBar.bar_size(7), Vector2i(106, 34))
	assert_eq(BuffBar.cell_rect(6), Rect2i(0, 18, 16, 16))
