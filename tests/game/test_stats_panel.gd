extends TestCase
## StatsPanel's cold badge (SPEC 10.2, task 26b): shown only while Warmth.is_cold() is true
## for the player, faded in and out without blinking.

const FRAME: float = 1.0 / 60.0

var _panel: StatsPanel = null
var _state: GameState = null


func before_each() -> void:
	_panel = StatsPanel.new()
	_state = GameState.new()
	_state.world.map = WorldMap.new(8, 8)
	_state.world.map.terrain.fill(Terrain.SNOW)
	for y: int in 8:
		_state.world.map.terrain[_state.world.map.index_of(Vector2i(0, y))] = Terrain.GRASS
	_state.players[1] = PlayerState.new(1)
	_stand_on(Vector2i(4, 4))


func after_each() -> void:
	_panel.free()


func _stand_on(tile: Vector2i) -> void:
	var player: PlayerState = _state.players[1]
	player.position = Vector2(tile * WorldMap.TILE_SIZE) + Vector2(8, 8)


## What the HUD does every frame.
func _update(frames: int) -> void:
	for i: int in frames:
		_panel.set_cold(Warmth.is_cold(_state, 1))
		_panel._process(FRAME)


func test_badge_follows_the_hunger_bar() -> void:
	var row: Node = _panel.hunger_bar.get_parent()
	assert_eq(_panel.cold_icon.get_parent(), row, "in the hunger row")
	assert_eq(_panel.cold_icon.get_index(), _panel.hunger_bar.get_index() + 1, "right after the bar")
	assert_eq(_panel.cold_icon.texture.get_size(), _panel.hunger_icon.texture.get_size(), "same badge size")


func test_badge_only_while_cold() -> void:
	assert_false(_panel.cold_icon.visible, "hidden at first")
	_update(60)
	assert_true(_panel.is_cold() and _panel.cold_icon.visible, "on snow without warmth")
	assert_eq(_panel.cold_icon.modulate.a, 1.0, "fully shown")
	_stand_on(Vector2i(0, 4))
	_update(60)
	assert_false(_panel.cold_icon.visible, "off the snow")
	_stand_on(Vector2i(4, 4))
	_update(60)
	assert_true(_panel.cold_icon.visible, "back on it")
	_state.players[1].equipment[&"armor"] = &"fur_armor"
	_update(60)
	assert_false(_panel.cold_icon.visible, "warm clothing")
	_state.players[1].equipment.erase(&"armor")
	_state.world.structures[Vector2i(6, 4)] = WorldState.make_structure_entry(&"campfire")
	_update(60)
	assert_false(_panel.cold_icon.visible, "by a campfire")


func test_badge_fades_without_blinking() -> void:
	var last: float = 0.0
	for i: int in 60:
		_update(1)
		assert_true(_panel.cold_icon.modulate.a >= last, "only ever rises")
		last = _panel.cold_icon.modulate.a
		if i == 0:
			assert_true(last > 0.0 and last < 1.0, "eased in, not popped: %f" % last)
	_stand_on(Vector2i(0, 4))
	for i: int in 60:
		_update(1)
		assert_true(_panel.cold_icon.modulate.a <= last, "only ever falls")
		last = _panel.cold_icon.modulate.a
	assert_eq(last, 0.0)
