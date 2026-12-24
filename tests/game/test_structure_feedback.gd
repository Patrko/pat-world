extends TestCase
## What damage, repair and the working pieces look like (SPEC 11.5): health bars, chips and
## collapses, teleporter and explosion effects, the lamps' light, the prompts and the
## container panel. Nodes not in the tree, driven by hand.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const AT: Vector2i = Vector2i(6, 4)
const VIEW: Rect2 = Rect2(0, 0, 480, 270)

var _state: GameState = null
var _player: PlayerState = null
var _nodes: Array[Node] = []


func before_each() -> void:
	_state = MapFixture.grass_state(30, 30)
	_player = MapFixture.add_player(_state, Vector2(15 * 16 + 8, 8 * 16 + 12))


func after_each() -> void:
	AccessOptions.reduce_flashing = false
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _put(tile: Vector2i, id: StringName, data: Dictionary = {}) -> void:
	var entry: Dictionary = WorldState.make_structure_entry(id)
	entry.merge(data, true)
	_state.world.put_structure(tile, entry)


func _event(type: StringName, data: Dictionary) -> GameEvent:
	return GameEvent.new(type, data, 1)


func _feedback() -> StructureFeedback:
	var view: WorldView = WorldViewScene.instantiate() as WorldView
	view.build_world(_state.world)
	var world: WorldFeedback = WorldFeedback.new()
	world.camera = null
	world.setup(view, null, null, null, null, null)
	var out: StructureFeedback = StructureFeedback.new()
	out.setup(world, ScreenShake.new())
	_nodes.append_array([out, world, view])
	return out


# --- Health bars -------------------------------------------------------------------

func test_bars_show_with_a_hammer_or_just_after_a_hit() -> void:
	_put(AT, &"stone_wall", {WorldState.KEY_HP: 40})
	_put(AT + Vector2i.RIGHT, &"stone_wall")
	var bars: StructureBars = StructureBars.new()
	_nodes.append(bars)
	bars.rebuild(_state.world)
	assert_eq(bars.tiles_shown(_state.world, false, VIEW), [] as Array[Vector2i])
	assert_eq(bars.tiles_shown(_state.world, true, VIEW), [AT] as Array[Vector2i])
	bars.apply_event(_state.world, _event(&"structure_damaged", {"tile": AT}))
	assert_eq(bars.tiles_shown(_state.world, false, VIEW), [AT] as Array[Vector2i])
	bars.update_view(_state.world, false, VIEW, StructureBars.HIT_SECONDS + 0.1)
	assert_eq(bars.tiles_shown(_state.world, false, VIEW), [] as Array[Vector2i])
	assert_eq(bars.tiles_shown(_state.world, true, Rect2(300, 0, 50, 50)), [] as Array[Vector2i], "off the screen")


func test_a_repaired_or_removed_piece_loses_its_bar() -> void:
	_put(AT, &"stone_wall", {WorldState.KEY_HP: 40})
	var bars: StructureBars = StructureBars.new()
	_nodes.append(bars)
	bars.rebuild(_state.world)
	_state.world.structures[AT].erase(WorldState.KEY_HP)
	bars.apply_event(_state.world, _event(&"structure_repaired", {"tile": AT}))
	assert_eq(bars.tiles_shown(_state.world, true, VIEW), [] as Array[Vector2i])
	_state.world.structures[AT][WorldState.KEY_HP] = 10
	bars.rebuild(_state.world)
	_state.world.structures.erase(AT)
	bars.apply_event(_state.world, _event(&"structure_removed", {"tile": AT}))
	assert_eq(bars.tiles_shown(_state.world, true, VIEW), [] as Array[Vector2i])


func test_the_bar_is_never_empty_while_it_stands() -> void:
	assert_eq(StructureBars.fill_width(1, 1000), 1)
	assert_eq(StructureBars.fill_width(1000, 1000), StructureBars.WIDTH)
	assert_eq(StructureBars.fill_width(0, 1000), 0)


# --- Damage ------------------------------------------------------------------------

func test_chips_are_of_the_material() -> void:
	assert_eq(StructureFeedback.chips_of(ContentDB.structure(&"brick_wall"))[0], FeedbackRules.CHIP_BRICK)
	assert_eq(StructureFeedback.chips_of(ContentDB.structure(&"stone_wall"))[0], FeedbackRules.CHIP_STONE)
	assert_eq(StructureFeedback.chips_of(ContentDB.structure(&"iron_wall"))[0], FeedbackRules.CHIP_IRON)
	assert_eq(StructureFeedback.chips_of(ContentDB.structure(&"hedge"))[0], FeedbackRules.CHIP_LEAF)
	assert_eq(StructureFeedback.chips_of(ContentDB.structure(&"wall"))[0], FeedbackRules.CHIP_WOOD)
	for id: StringName in ContentDB.structure_ids():
		for kind: StringName in StructureFeedback.chips_of(ContentDB.structure(id)):
			assert_true(WorldFeedback.CHIP_COLORS.has(kind) or WorldFeedback.CHIP_ART.has(kind), "%s %s" % [id, kind])


func test_a_blow_throws_chips_and_shakes_the_piece() -> void:
	_put(AT, &"brick_wall")
	var fx: StructureFeedback = _feedback()
	fx._on_event(_event(&"structure_damaged", {"tile": AT, "id": &"brick_wall", "amount": 5, "source": Vector2(0, 72)}))
	assert_true(fx.feedback.chips.alive > 0)
	assert_not_null(fx.feedback.effects.effect_on(SpriteEffects.TARGET_STRUCTURE, AT))


func test_a_broken_piece_crumbles_and_a_taken_one_shrinks() -> void:
	_put(AT, &"brick_wall")
	var fx: StructureFeedback = _feedback()
	fx._on_event(_event(&"structure_destroyed", {"tile": AT, "id": &"brick_wall"}))
	assert_true(fx.feedback.collapsing.has(AT))
	fx.feedback._on_structure_removed(0, AT, &"brick_wall")
	assert_eq(fx.feedback.ghosts.records()[0].kind, FxSprites.GHOST_CRUMBLE)
	assert_false(fx.feedback.collapsing.has(AT))
	fx.feedback._on_structure_removed(1, AT, &"brick_wall")
	assert_eq(fx.feedback.ghosts.records()[1].kind, FxSprites.GHOST_SHRINK)


func test_a_new_floor_and_roof_pop_in() -> void:
	_state.world.floors[AT] = &"floor"
	_state.world.roofs[AT] = &"thatch_roof"
	var fx: StructureFeedback = _feedback()
	fx._on_event(_event(&"structure_placed", {"tile": AT, "id": &"floor"}))
	fx._on_event(_event(&"structure_placed", {"tile": AT, "id": &"thatch_roof"}))
	var shown: int = 0
	for pop: StructureFeedback.Pop in fx._pops:
		shown += 1 if pop.sprite.visible else 0
	assert_eq(shown, 2)
	for i: int in 10:
		fx._process(0.05)
	for pop: StructureFeedback.Pop in fx._pops:
		assert_false(pop.sprite.visible)


# --- Teleporter, explosion, sand ---------------------------------------------------

func test_effects_run_without_errors_for_every_event() -> void:
	_put(AT, &"teleporter", {WorldState.KEY_LINK: 1})
	_put(AT + Vector2i(2, 0), &"cannon")
	var fx: StructureFeedback = _feedback()
	var at: Vector2 = WorldState.tile_center(AT)
	fx._on_event(_event(&"player_teleported", {"from": at, "position": at + Vector2(80, 0), "tile": AT, "to_tile": AT + Vector2i(5, 0)}))
	fx._on_event(_event(&"teleporter_linked", {"tile": AT, "link": 1}))
	fx._on_event(_event(&"turret_fired", {"tile": AT + Vector2i(2, 0), "id": &"cannon", "position": at + Vector2(90, 0)}))
	fx._on_event(_event(&"alarm_rang", {"tile": AT, "position": at, "def_id": &"goblin"}))
	fx._on_event(_event(&"sprinkler_watered", {"tile": AT, "tiles": []}))
	fx._on_event(_event(&"trap_triggered", {"tile": AT}))
	fx._on_event(_event(&"structure_repaired", {"tile": AT, "hp": 5}))
	fx._on_event(_event(&"structure_collected", {"tile": AT, "item_id": &"honey", "count": 2}))
	fx._on_event(_event(&"sand_dug", {"tile": AT}))
	assert_true(fx.feedback.chips.alive > 0)


func _bright_rings(fx: StructureFeedback) -> int:
	var n: int = 0
	for child: Node in fx.feedback.fx_layer.get_children():
		if child is ArcFlash and (child as ArcFlash).fill_alpha > 0.0:
			n += 1
	return n


func test_an_explosion_flashes_only_when_allowed() -> void:
	var fx: StructureFeedback = _feedback()
	AccessOptions.reduce_flashing = true
	fx.explosion_fx(Vector2(200, 130), 40.0)
	assert_eq(_bright_rings(fx), 0)
	AccessOptions.reduce_flashing = false
	fx.explosion_fx(Vector2(200, 130), 40.0)
	assert_eq(_bright_rings(fx), 2)


func test_refusals_the_player_cannot_see_are_explained() -> void:
	assert_eq(StructureFeedback.hint_for(&"interact", "nothing ready yet"), "No honey yet")
	assert_eq(StructureFeedback.hint_for(&"interact", "out of reach"), "")
	assert_eq(StructureFeedback.hint_for(&"attack", "nothing ready yet"), "")


func test_a_teleporter_puts_the_controller_at_the_other_end() -> void:
	var controller: PlayerController = PlayerController.new()
	_nodes.append(controller)
	controller.player_id = 1
	controller._on_event(GameEvent.new(&"player_teleported", {"position": Vector2(500, 90)}, 2))
	assert_ne(controller.predicted, Vector2(500, 90), "somebody else")
	controller._on_event(GameEvent.new(&"player_teleported", {"position": Vector2(500, 90)}, 1))
	assert_eq(controller.predicted, Vector2(500, 90))
	assert_eq(controller.previous, Vector2(500, 90), "no sliding across the map")


# --- Lights ------------------------------------------------------------------------

func test_every_lamp_has_its_own_look() -> void:
	for id: StringName in [&"wall_torch", &"street_lamp", &"brazier", &"star_lamp", &"cauldron", &"teleporter"]:
		assert_true(LightLayer.LOOKS.has(id), id)
	var star: Color = LightLayer.look_for(&"star_lamp")["glow"]
	assert_true(star.b > star.r and star.r > star.g, "lilac")


func test_a_teleporter_glows_in_its_colour() -> void:
	_put(AT, &"teleporter", {WorldState.KEY_LINK: 2})
	var lights: LightLayer = LightLayer.new()
	_nodes.append(lights)
	lights.build(_state.world)
	assert_eq(lights.light_at(AT).color, StructureFrames.LINK_COLORS[2])
	_state.world.structures[AT][WorldState.KEY_LINK] = 0
	lights.refresh_tile(_state.world, AT)
	assert_eq(lights.light_at(AT).color, StructureFrames.LINK_COLORS[0])


# --- Prompts and containers --------------------------------------------------------

func _verb(tile: Vector2i) -> String:
	var target: Dictionary = {"kind": Interaction.KIND_STRUCTURE, "tile": tile, "id": _state.world.structure_id_at(tile)}
	return StructureVerbs.for_state(HudModel.interaction_verb(target), _state, _player, target)


func test_the_prompt_says_what_e_does() -> void:
	_put(AT, &"beehive")
	assert_eq(_verb(AT), "", "no honey, no prompt")
	_state.world.structures[AT][WorldState.KEY_STOCK] = 2
	assert_eq(_verb(AT), "Collect honey")
	for id: StringName in [&"ballista", &"cannon"]:
		_put(AT, id)
		assert_eq(_verb(AT), "Load")
	_put(AT, &"feeding_trough")
	assert_eq(_verb(AT), "Fill")
	_put(AT, &"barrel")
	assert_eq(_verb(AT), "Open")


func test_the_prompt_of_a_teleporter() -> void:
	_put(AT, &"teleporter", {WorldState.KEY_LINK: 0})
	assert_eq(_verb(AT), StructureVerbs.VERB_ALONE)
	_put(AT + Vector2i(10, 0), &"teleporter", {WorldState.KEY_LINK: 0})
	assert_eq(_verb(AT), "Teleport")
	_player.teleport_cooldown_ticks = 10
	assert_eq(_verb(AT), StructureVerbs.VERB_WAIT)
	_player.inventory.set_slot(_player.hotbar_index, ItemStack.new(&"hammer", 1))
	assert_eq(_verb(AT), StructureVerbs.VERB_COLOUR)


func test_the_container_panel_fits_every_size() -> void:
	assert_eq(ChestPanel.columns_for(3), 3)
	assert_eq(ChestPanel.columns_for(4), 4)
	assert_eq(ChestPanel.columns_for(12), 4)
	assert_eq(ChestPanel.columns_for(16), 4)
	assert_eq(ChestPanel.columns_for(32), 8)
	assert_eq(ChestPanel.hint_for(ContentDB.structure(&"ballista")), "Put in arrows")
	assert_true(ChestPanel.hint_for(ContentDB.structure(&"feeding_trough")).begins_with("Put in food"))
	assert_eq(ChestPanel.hint_for(ContentDB.structure(&"chest")), "")


func test_the_hammer_outlines_what_it_would_mend_in_green() -> void:
	_put(AT, &"stone_wall", {WorldState.KEY_HP: 10})
	_player.position = Vector2(7 * 16 + 8, 4 * 16 + 12)
	_player.inventory.set_slot(_player.hotbar_index, ItemStack.new(&"hammer", 1))
	assert_eq(BuildPreview.mode_for(_state, 1, AT), BuildPreview.MODE_REMOVE, "no stone")
	_player.inventory.add(ContentDB.structure(&"stone_wall").repair_item, 3)
	assert_eq(BuildPreview.mode_for(_state, 1, AT), BuildPreview.MODE_REPAIR)
