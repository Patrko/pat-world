extends TestCase
## Tutorial hints (SPEC 11.9): when each one fits, one at a time and once, what settles one,
## never in a fight or over a window, and the file of the seen ones.

const PATH: String = "user://_test_hints.cfg"
const WORLD: String = "test_1"

var _fx: NpcFixture
var _guide: HintGuide
var _path_before: String


func before_each() -> void:
	_path_before = HintStore.path
	HintStore.path = PATH
	DirAccess.remove_absolute(PATH)
	_fx = NpcFixture.new()
	_fx.freeze_npcs()
	_fx.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	_fx.put_player(Vector2i(24, 24))
	_guide = HintGuide.new()
	_guide.start(WORLD, 1)


func after_each() -> void:
	DirAccess.remove_absolute(PATH)
	HintStore.path = _path_before


func _run(seconds: float, blocked: bool = false) -> void:
	for i: int in ceili(seconds / 0.25):
		_guide.advance(0.25, _fx.state, _fx.player, blocked)


func _wants(id: StringName) -> bool:
	return HintRules.wanted(_fx.state, _fx.player, id)


func _event(type: StringName, data: Dictionary = {}) -> GameEvent:
	return GameEvent.new(type, data, 1)


func test_nothing_to_say_in_an_empty_field() -> void:
	assert_eq(HintRules.first_wanted(_fx.state, _fx.player, {}), &"")
	_run(20.0)
	assert_eq(_guide.shown, &"")


func test_every_hint_has_its_moment() -> void:
	var player: PlayerState = _fx.player
	assert_false(_wants(HintRules.TREE))
	var tile: Vector2i = Vector2i(26, 24)
	_fx.state.world.map.nodes[tile] = &"oak_tree"
	assert_true(_wants(HintRules.TREE))
	assert_false(_wants(HintRules.STUMP))
	assert_false(_wants(HintRules.NIGHT))
	_fx.state.clock.tick_in_day = ClockState.ticks_at(23, 0)
	assert_true(_wants(HintRules.NIGHT))
	_fx.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	Animals.spawn(_fx.state, &"chicken", player.position + Vector2(30, 0), 1)
	assert_false(_wants(HintRules.ANIMAL), "one's own chicken")
	Animals.spawn(_fx.state, &"chicken", player.position + Vector2(30, 0))
	assert_true(_wants(HintRules.ANIMAL))
	player.inventory.set_slot(0, ItemStack.new(&"wood", HintRules.BUILD_WOOD))
	assert_true(_wants(HintRules.BUILD))
	assert_false(_wants(HintRules.COOKING))
	player.inventory.set_slot(1, ItemStack.new(&"raw_meat", 1))
	assert_true(_wants(HintRules.COOKING))
	player.inventory.set_slot(2, ItemStack.new(&"sapling", 1))
	assert_true(_wants(HintRules.SAPLING))
	assert_false(_wants(HintRules.FISHING))
	_fx.state.world.map.terrain[_fx.state.world.map.index_of(Vector2i(24, 22))] = Terrain.WATER_SHALLOW
	assert_true(_wants(HintRules.FISHING))
	assert_false(_wants(HintRules.FRIENDS), "not on the first day")
	_fx.state.clock.day = 2
	assert_true(_wants(HintRules.FRIENDS))


func test_people_then_jobs_and_gifts() -> void:
	_fx.put_player(NpcFixture.PLAYER_TILE)
	assert_true(_wants(HintRules.NPC))
	assert_false(_wants(HintRules.GIFTS) or _wants(HintRules.JOBS), "a stranger")
	_fx.talk(&"hermit")
	_fx.run(CloseDialogueCommand.new())
	assert_false(_wants(HintRules.NPC), "known now")
	Jobs.draw_daily(_fx.state)
	assert_eq(_wants(HintRules.JOBS), Jobs.status(_fx.state, _fx.player, &"hermit") == Jobs.STATUS_AVAILABLE)
	_fx.player.inventory.set_slot(0, ItemStack.new(&"berries", 1))
	assert_true(_wants(HintRules.GIFTS))


func test_one_at_a_time_and_once() -> void:
	_fx.state.world.map.nodes[Vector2i(26, 24)] = &"oak_tree"
	_fx.player.inventory.set_slot(0, ItemStack.new(&"wood", 20))
	_run(HintGuide.FIRST_WAIT - 1.0)
	assert_eq(_guide.shown, &"", "not in the first moment")
	_run(2.0)
	assert_eq(_guide.shown, HintRules.TREE)
	_run(HintGuide.SHOW_SECONDS)
	assert_eq(_guide.shown, &"", "goes by itself")
	_run(HintGuide.PAUSE - 2.0)
	assert_eq(_guide.shown, &"", "a pause between two")
	_run(3.0)
	assert_eq(_guide.shown, HintRules.BUILD)
	_guide.close()
	_run(60.0)
	assert_eq(_guide.shown, &"", "never again")
	var again: HintGuide = HintGuide.new()
	again.start(WORLD, 1)
	assert_true(again.seen.has(HintRules.TREE) and again.seen.has(HintRules.BUILD), "not after a restart either")
	again.start("another_2", 1)
	assert_true(again.seen.is_empty(), "but in another world")


func test_doing_it_closes_it() -> void:
	_fx.state.world.map.nodes[Vector2i(26, 24)] = &"oak_tree"
	_run(HintGuide.FIRST_WAIT + 1.0)
	assert_eq(_guide.shown, HintRules.TREE)
	_guide.on_event(_event(&"node_depleted", {"depleted_to": NodeDef.DEPLETED_PICKED}))
	assert_eq(_guide.shown, HintRules.TREE, "that was a bush")
	_guide.on_event(_event(&"node_depleted", {"depleted_to": NodeDef.DEPLETED_STUMP}))
	assert_eq(_guide.shown, &"")
	_guide.on_event(_event(&"gift_given"))
	assert_true(_guide.seen.has(HintRules.GIFTS), "who knows it already needs no hint")


func test_never_in_a_fight_or_over_a_window() -> void:
	_fx.state.world.map.nodes[Vector2i(26, 24)] = &"oak_tree"
	_run(20.0, true)
	assert_eq(_guide.shown, &"", "a window is open")
	var slime: EntityState = Enemies.spawn(_fx.state, &"slime", _fx.player.position + Vector2(50, 0))
	_run(5.0)
	assert_eq(_guide.shown, &"", "an enemy is near")
	_fx.state.entities.erase(slime.id)
	_run(1.0)
	assert_eq(_guide.shown, HintRules.TREE)
	_run(1.0, true)
	assert_eq(_guide.shown, &"")
	assert_false(_guide.seen.has(HintRules.TREE), "too short to read: it comes back")
	_run(HintGuide.PAUSE + 1.0)
	assert_eq(_guide.shown, HintRules.TREE)


func test_an_old_world_gets_no_basics() -> void:
	_guide.start("old_3", 9)
	for id: StringName in HintRules.BASICS:
		assert_true(_guide.seen.has(id))
	assert_false(_guide.seen.has(HintRules.GIFTS))


func test_worlds_in_the_file() -> void:
	assert_eq(HintStore.world_key("", 5, false), "", "not saved: no hints")
	assert_ne(HintStore.world_key("a", 5, false), HintStore.world_key("a", 6, false))
	assert_ne(HintStore.world_key("", 5, true), "")


func test_the_panel() -> void:
	for id: StringName in HintRules.TEXTS:
		for big: bool in [false, true]:
			AccessOptions.big_messages = big
			var view: HintView = HintView.new()
			view.show_hint(id, 1.0)
			assert_true(view.panel.visible)
			assert_false(view.text_label.text.contains("{"), "the keys have names: %s" % view.text_label.text)
			assert_true(view.text_label.text.count("\n") <= (2 if big else 1), "few lines: %s" % view.text_label.text)
			assert_true(Rect2(0, 0, 480, 240).encloses(view.panel.get_rect()), "%s: %s" % [id, view.panel.get_rect()])
			view.show_hint(&"", 0.0)
			assert_false(view.panel.visible)
			view.free()
	AccessOptions.big_messages = false


func test_blood_moon_and_doused_fire() -> void:
	var state: GameState = _fx.state
	assert_false(_wants(HintRules.BLOOD_MOON))
	state.world.events.enabled = true
	state.world.events.moon_day = state.clock.day
	assert_true(_wants(HintRules.BLOOD_MOON), "already by day")
	state.clock.tick_in_day = ClockState.ticks_at(20, 30)
	assert_true(_wants(HintRules.BLOOD_MOON))
	assert_false(_wants(HintRules.NIGHT), "no bed helps tonight")
	state.world.events.moon_active = true
	assert_false(_wants(HintRules.BLOOD_MOON))
	var tile: Vector2i = Vector2i(26, 24)
	state.world.structures[tile] = WorldState.make_structure_entry(&"campfire")
	assert_false(_wants(HintRules.FIRE_OUT))
	state.world.structures[tile][WorldState.KEY_OUT] = 1
	assert_true(_wants(HintRules.FIRE_OUT))
	assert_eq(HintRules.settled_by(_event(&"campfire_lit")), [HintRules.FIRE_OUT])
