extends TestCase
## The build menu (SPEC 11.5): the model behind it (tabs, picks, details), its panel and the
## panel rules of the B key.

var _state: GameState = null
var _player: PlayerState = null
var _model: BuildMenuModel = null
var _panel: BuildMenuPanel = null
var _chosen: Array[StringName] = []


func before_each() -> void:
	_state = MapFixture.grass_state(30, 30)
	_player = MapFixture.add_player(_state, Vector2(15 * 16 + 8, 15 * 16 + 12))
	_model = BuildMenuModel.new()
	_chosen = []


func after_each() -> void:
	if _panel != null:
		_panel.free()
		_panel = null


func _open_panel() -> BuildMenuPanel:
	_panel = BuildMenuPanel.new()
	_panel.piece_chosen.connect(func(id: StringName) -> void: _chosen.append(id))
	_panel.bind(_state)
	return _panel


func _press(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _note_texts(details: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for note: Dictionary in details["notes"]:
		out.append(str(note["text"]))
	return out


# --- Model -------------------------------------------------------------------------

func test_it_opens_on_the_first_tab_and_first_piece() -> void:
	_model.refresh(_state, 1)
	assert_eq(_model.tab, &"walls")
	assert_eq(_model.selected(), &"wall")


func test_every_tab_has_pieces_and_every_piece_a_sentence() -> void:
	assert_eq(BuildMenuModel.tabs().size(), 7)
	for tab: StringName in BuildMenuModel.tabs():
		for def: StructureDef in BuildMenu.pieces(tab):
			var about: String = BuildTexts.about(def.id)
			assert_false(about.is_empty(), "%s has no sentence" % def.id)
			var lines: PackedStringArray = TextWrap.lines(about, TextWrap.theme_font(), TextWrap.theme_font_size(), BuildMenuPanel.DETAILS_WIDTH)
			assert_true(lines.size() <= 2, "%s: more than two lines" % def.id)


func test_the_tabs_go_round_and_remember_their_piece() -> void:
	_model.refresh(_state, 1)
	_model.move(Vector2i.RIGHT)
	var picked: StringName = _model.selected()
	assert_eq(picked, &"fence")
	_model.step_tab(-1)
	_model.refresh(_state, 1)
	assert_eq(_model.tab, &"light", "round and round")
	_model.step_tab(1)
	_model.refresh(_state, 1)
	assert_eq(_model.selected(), picked)


func test_the_arrows_stay_in_the_grid() -> void:
	_model.refresh(_state, 1)
	_model.move(Vector2i.LEFT)
	_model.move(Vector2i.UP)
	assert_eq(_model.index_of(_model.selected()), 0)
	_model.move(Vector2i.DOWN)
	assert_eq(_model.index_of(_model.selected()), BuildMenuModel.COLUMNS)
	for i: int in 9:
		_model.move(Vector2i.RIGHT)
	assert_eq(_model.index_of(_model.selected()), _model.entries.size() - 1)
	_model.move(Vector2i.DOWN)
	assert_eq(_model.index_of(_model.selected()), _model.entries.size() - 1)


func test_details_name_the_price_and_what_is_missing() -> void:
	_player.inventory.add(&"stone", 1)
	_model.select(&"stone_wall")
	_model.refresh(_state, 1)
	var details: Dictionary = _model.details(_state, 1)
	assert_eq(details["name"], "Stone Wall")
	var costs: Array = details["costs"]
	assert_eq(costs.size(), ContentDB.recipe(&"stone_wall").inputs.size())
	assert_true(costs[0]["missing"])
	assert_eq(costs[0]["have"], 1)
	assert_true(_note_texts(details).has("Strength 160"))


func test_a_workbench_piece_says_so_until_one_is_near_or_one_is_carried() -> void:
	_model.select(&"brick_wall")
	_model.refresh(_state, 1)
	assert_true(_note_texts(_model.details(_state, 1)).has("Needs a workbench nearby"))
	_player.inventory.add(&"brick_wall", 3)
	_model.refresh(_state, 1)
	var notes: Array[String] = _note_texts(_model.details(_state, 1))
	assert_true(notes.has("3 ready to place"))
	assert_false(notes.has("Needs a workbench nearby"))


func test_pieces_left_counts_the_carried_and_what_the_materials_make() -> void:
	var recipe: RecipeDef = ContentDB.recipe(&"torch")
	for item_id: StringName in recipe.inputs:
		_player.inventory.add(item_id, recipe.inputs[item_id] * 2)
	_player.inventory.add(&"torch", 1)
	var entry: BuildMenu.Entry = BuildMenu.entry_for(_state, _player, ContentDB.structure(&"torch"))
	assert_eq(BuildMenuModel.pieces_left(entry, _player.inventory), 1 + 2 * recipe.output_count)
	var brick: BuildMenu.Entry = BuildMenu.entry_for(_state, _player, ContentDB.structure(&"brick_wall"))
	_player.inventory.add(&"brick", 20)
	assert_eq(BuildMenuModel.pieces_left(brick, _player.inventory), 0, "no workbench, no bricks laid")


func test_stepping_through_a_tab_goes_round() -> void:
	assert_eq(BuildMenuModel.neighbour(&"wall", 1), &"fence")
	assert_eq(BuildMenuModel.neighbour(&"wall", -1), &"tile_roof")


# --- Panel -------------------------------------------------------------------------

func test_the_panel_shows_the_tab_dimmed_and_counted() -> void:
	_player.inventory.add(&"stone_wall", 3)
	var panel: BuildMenuPanel = _open_panel()
	var cell: BuildCell = panel.cells[4]
	assert_eq(cell.structure_id, &"stone_wall")
	assert_eq((cell.get_node(^"Count") as Label).text, "x3")
	assert_almost_eq((cell.get_node(^"Icon") as TextureRect).modulate.a, 1.0)
	assert_almost_eq((panel.cells[5].get_node(^"Icon") as TextureRect).modulate.a, BuildCell.DIM_ALPHA)
	assert_eq(panel.cells[29].structure_id, &"")


func test_the_keys_walk_through_the_menu_and_choose() -> void:
	var panel: BuildMenuPanel = _open_panel()
	assert_true(panel.handle_key(_press(&"interact")))
	assert_eq(panel.model.tab, &"floors")
	assert_true(panel.handle_key(_press(&"skill_1")))
	assert_true(panel.handle_key(_press(&"move_right")))
	assert_eq(panel.selected(), &"fence")
	assert_true(panel.handle_key(_press(&"ui_accept")))
	assert_eq(_chosen, [&"fence"] as Array[StringName], "also what he cannot pay yet")
	assert_false(panel.handle_key(_press(&"hotbar_3")))


func test_the_panel_draws_nothing_new_without_a_change() -> void:
	var panel: BuildMenuPanel = _open_panel()
	var first: Node = panel.costs_box.get_child(0)
	panel.bind(_state)
	assert_eq(panel.costs_box.get_child(0), first)


func test_it_fits_above_the_hotbar() -> void:
	var panel: BuildMenuPanel = _open_panel()
	for tab: StringName in BuildMenuModel.tabs():
		panel.open_tab(tab)
		for entry: BuildMenu.Entry in panel.model.entries:
			panel.select(entry.structure_id)
			var fitted: Vector2 = panel.get_combined_minimum_size()
			assert_true(fitted.x <= 472.0 and fitted.y <= 226.0, "%s: %s" % [entry.structure_id, fitted])


func test_b_opens_and_closes_the_menu() -> void:
	assert_eq(PanelRules.after_action(PanelRules.NONE, PanelRules.ACTION_BUILD), PanelRules.BUILD)
	assert_eq(PanelRules.after_action(PanelRules.INVENTORY, PanelRules.ACTION_BUILD), PanelRules.BUILD)
	assert_eq(PanelRules.after_action(PanelRules.BUILD, PanelRules.ACTION_BUILD), PanelRules.NONE)
	assert_eq(PanelRules.after_action(PanelRules.BUILD, PanelRules.ACTION_CLOSE), PanelRules.NONE)
