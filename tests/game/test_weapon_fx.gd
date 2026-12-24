extends TestCase
## How the weapons, potions and skills of version 2.0 look (SPEC 11.7, src/game/weapons/):
## the pools, what a new state leaves behind, explosions and their shake, the throw of a bomb,
## the bodies of players with strong effects, the hook's preview and the HUD parts. Nodes not
## in the tree, driven by hand.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const FEET: Vector2 = Vector2(200, 140)
const STEP: float = 1.0 / 60.0

var _state: GameState = null
var _player: PlayerState = null
var _nodes: Array[Node] = []
var _fx: WeaponFx = null
var _view: PlayerView = null


func before_each() -> void:
	_state = MapFixture.grass_state(40, 30)
	_player = MapFixture.add_player(_state, FEET)


func after_each() -> void:
	AccessOptions.reduce_flashing = false
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	_fx = null


## The effects over the state's world, with a view for player 1 and one for each friend.
func _build() -> WeaponFx:
	var world_view: WorldView = WorldViewScene.instantiate() as WorldView
	world_view.build_world(_state.world)
	var controller: PlayerController = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = controller
	_view.position = FEET
	world_view.entities_root.add_child(_view)
	var others: RemotePlayersView = RemotePlayersView.new()
	others.own_view = _view
	world_view.entities_root.add_child(others)
	var combat: CombatViews = CombatViews.new()
	combat.setup(world_view.entities_root, world_view, _view, null)
	combat.others = others
	var feedback: WorldFeedback = WorldFeedback.new()
	feedback.setup(world_view, _view, null, combat.numbers, null, null)
	feedback.others = others
	others.update_views(_state)
	_fx = WeaponFx.new()
	_fx.setup(feedback, combat, null, others)
	_nodes.append_array([_fx, feedback, combat, controller, world_view])
	_fx.update(_state, 0.0)
	return _fx


func _event(type: StringName, data: Dictionary, player_id: int = 1) -> void:
	_fx._on_event(GameEvent.new(type, data, player_id))


func _hold(item: StringName, count: int = 1) -> void:
	_player.inventory.set_slot(0, ItemStack.new(item, count))
	_player.hotbar_index = 0


# --- Pools ---------------------------------------------------------------------------

func test_a_full_pool_takes_over_the_oldest() -> void:
	var canvas: FxCanvas = FxCanvas.new(4)
	_nodes.append(canvas)
	for i: int in 9:
		canvas.ring(Vector2(i, 0), 1.0, 5.0, Color.WHITE, 1.0, 1.0)
	assert_eq(canvas.active_count(), 4)
	var places: Array[float] = []
	for item: FxCanvas.Item in canvas.items():
		places.append(item.at.x)
	places.sort()
	assert_eq(places, [5.0, 6.0, 7.0, 8.0] as Array[float], "the last four live")
	canvas.advance(1.1)
	assert_eq(canvas.active_count(), 0)


func test_every_strip_used_exists() -> void:
	for id: StringName in [&"bomb", &"boomerang", &"crossbow_bolt", &"fire_staff", &"ice_staff", &"star_sword", &"grapple_hook",
			&"explosion", &"fireball_hit", &"ice_hit", &"lightning_hit", &"lightning_flash", &"hammer_slam", &"crater", &"meteor",
			&"meteor_trail", &"meteor_hit", &"whirlwind", &"shadow_step", &"shadow_smoke", &"dust_puff"]:
		var sheet: FxSheet = FxSheet.of(id)
		if assert_true(sheet != null, String(id)):
			assert_true(Rect2(Vector2.ZERO, sheet.texture.get_size()).encloses(sheet.region(sheet.frames - 1)), String(id))


func test_effects_add_no_nodes_and_end_by_themselves() -> void:
	_build()
	var top: Node = _fx.air.get_parent()
	var before: int = top.get_child_count() + _fx.get_child_count()
	for i: int in 30:
		_event(&"explosion", {"position": FEET + Vector2(i * 3, 0), "radius": 36.0, "source": &"bomb"})
		_event(&"lightning_struck", {"from": FEET, "positions": [FEET + Vector2(50, i)], "entity_ids": [], "wet": []})
		_event(&"ground_slam", {"position": FEET, "radius": 26.0})
	assert_eq(top.get_child_count() + _fx.get_child_count(), before)
	assert_true(_fx.active_count() > 0)
	for i: int in 400:
		_fx.update(_state, STEP)
	assert_eq(_fx.active_count(), 0, "all over after a few seconds")


func test_a_new_state_leaves_nothing_behind() -> void:
	_build()
	_event(&"explosion", {"position": FEET, "radius": 36.0, "source": &"bomb"})
	_event(&"grapple_used", {"to": FEET + Vector2(60, 0), "landing": FEET + Vector2(50, 0), "entity_id": 0, "ticks": 5})
	_player.skill_ticks[&"meteor_strike"] = 10
	_player.skill_targets[&"meteor_strike"] = FEET + Vector2(50, 0)
	_fx.update(_state, STEP)
	assert_true(_fx.active_count() > 3)
	assert_eq(_fx.marks.count(), 1)
	_fx.resync()
	assert_eq(_fx.active_count(), 0)
	assert_eq(_fx.marks.count(), 0)
	assert_eq(_fx.ropes.active_count(), 0)


func test_lights_only_burn_in_the_dark_and_the_weakest_gives_way() -> void:
	var lights: FxLights = FxLights.new()
	_nodes.append(lights)
	for i: int in FxLights.COUNT + 5:
		lights.flash(Vector2(i, 0), FxLights.SMALL, Color.RED, 1.0)
	assert_eq(lights.active_count(), FxLights.COUNT)
	lights.advance(STEP, 0.0)
	assert_false((lights.get_child(0) as PointLight2D).visible, "by day")
	lights.advance(STEP, 1.0)
	assert_true((lights.get_child(0) as PointLight2D).visible, "at night")
	lights.clear()
	lights.hold(7, Vector2.ZERO, FxLights.SMALL, Color.RED)
	lights.advance(STEP, 1.0)
	assert_eq(lights.active_count(), 1)
	lights.advance(STEP, 1.0)
	assert_eq(lights.active_count(), 0, "not held any more")


# --- Explosions ----------------------------------------------------------------------

func test_a_blast_shakes_less_far_away() -> void:
	assert_true(BlastFx.shake_px(36.0, 20.0) > BlastFx.shake_px(36.0, 180.0))
	assert_true(BlastFx.shake_px(22.0, 20.0) < BlastFx.shake_px(40.0, 20.0))
	assert_eq(BlastFx.shake_px(36.0, BlastFx.SHAKE_REACH), 0)


## The first record that lives.
func _first() -> FxCanvas.Item:
	for item: FxCanvas.Item in _fx.glow.items():
		if item.active and item.kind == FxCanvas.STRIP:
			return item
	return null


func _bright_discs() -> int:
	var n: int = 0
	for item: FxCanvas.Item in _fx.glow.items():
		if item.active and item.kind == FxCanvas.DISC:
			n += 1
	return n


func test_an_explosion_flashes_only_when_allowed() -> void:
	_build()
	AccessOptions.reduce_flashing = true
	_event(&"explosion", {"position": FEET, "radius": 36.0, "source": &"bomb"})
	assert_eq(_bright_discs(), 0)
	assert_eq(_first().frame, 1, "without the white first picture")
	_fx.resync()
	AccessOptions.reduce_flashing = false
	_event(&"explosion", {"position": FEET, "radius": 36.0, "source": &"bomb"})
	assert_eq(_bright_discs(), 1)


func test_the_picture_fits_the_source_and_size() -> void:
	_build()
	for case: Array in [[36.0, &"bomb", &"explosion"], [22.0, &"fire_staff", &"fireball_hit"], [40.0, &"meteor", &"meteor_hit"]]:
		_fx.resync()
		_event(&"explosion", {"position": FEET, "radius": case[0], "source": case[1]})
		assert_eq(_first().sheet.id, case[2])


# --- Bombs ---------------------------------------------------------------------------

func test_a_bomb_flies_in_an_arc_and_lies_still() -> void:
	var way: float = 100.0
	assert_true(ThrownLook.arc_height(0.5, way) > ThrownLook.arc_height(0.1, way))
	assert_eq(ThrownLook.arc_height(1.0, way), ThrownLook.LYING_PX)
	assert_eq(ThrownLook.arc_height(0.0, way), ThrownLook.HAND_PX)
	assert_true(ThrownLook.blink_seconds(1.0) > ThrownLook.blink_seconds(0.2), "it blinks faster and faster")


func test_a_bomb_marks_its_place_until_it_is_gone() -> void:
	_build()
	_hold(&"bomb", 3)
	var weapon: Combat.Weapon = Combat.weapon_of(_player)
	var bomb: EntityState = ThrownWeapons.throw_bomb(_state, _player, weapon, Vector2.RIGHT, 80.0, SpecialWeapons.BOMB_FUSE_TICKS)
	var projectiles: ProjectilesView = _fx.combat.projectiles
	projectiles.sync(_state)
	_fx.update(_state, STEP)
	assert_eq(_fx.marks.count(), 1)
	assert_true(_fx.marks.mark(0).at.distance_to(bomb.position + Vector2(80, 0)) < 2.0, "where it comes down")
	assert_eq(_fx.marks.mark(0).radius, 36.0)
	assert_true(_fx.marks.mark(0).has_cross)
	projectiles.on_projectile_removed(bomb.id, bomb.position, _state.tick, "exploded")
	_fx.update(_state, STEP)
	assert_eq(_fx.marks.count(), 0)


# --- Bodies --------------------------------------------------------------------------

func _let_go(seconds: float) -> void:
	for i: int in ceili(seconds / STEP):
		_fx.update(_state, STEP)


func test_a_giant_is_drawn_at_exactly_twice_the_size() -> void:
	_build()
	var head: int = _view.head_height()
	_player.buffs[&"giant"] = 100
	_fx.update(_state, STEP)
	assert_true(_view.visual.scale.y > 1.0 and _view.visual.scale.y < 2.0, "it grows")
	_let_go(0.5)
	assert_eq(_view.visual.scale, Vector2(2, 2))
	assert_eq(_view.shadow.scale, Vector2(2, 2))
	assert_eq(_view.visual.position, Vector2.ZERO, "the feet stay where they are")
	assert_eq(_view.head_height(), head * 2, "names and texts go higher")
	_player.buffs.clear()
	_let_go(0.5)
	assert_eq(_view.visual.scale, Vector2.ONE)


func test_a_loaded_giant_does_not_grow_again() -> void:
	_player.buffs[&"giant"] = 100
	_build()
	assert_eq(_view.visual.scale, Vector2(2, 2))


func test_an_invisible_player_is_an_outline() -> void:
	_build()
	assert_null(_view.visual._sprite.material)
	_player.buffs[&"invisible"] = 100
	_fx.update(_state, STEP)
	var look: ShaderMaterial = _view.visual._sprite.material as ShaderMaterial
	if assert_true(look != null):
		assert_eq(look.get_shader_parameter(&"hidden"), 1.0)
	_view.visual.flash()
	_view.visual._end_flash()
	assert_eq(_view.visual._sprite.material, look, "after a hit flash too")
	_player.buffs.clear()
	_fx.update(_state, STEP)
	assert_null(_view.visual._sprite.material)


func test_the_blades_spin_while_the_state_says_so() -> void:
	_build()
	assert_false(_view.power.is_whirling)
	_player.skill_ticks[&"whirlwind"] = 40
	_fx.update(_state, STEP)
	assert_true(_view.power.is_whirling and _view.power._blade.visible)
	_player.skill_ticks.clear()
	_fx.update(_state, STEP)
	assert_false(_view.power._blade.visible)


func test_the_weapon_points_along_the_aim() -> void:
	assert_eq(PowerLook.turn_for(Vector2.RIGHT, false), 0)
	assert_eq(PowerLook.turn_for(Vector2.LEFT, false), 3)
	assert_eq(PowerLook.turn_for(Vector2(1, 1).normalized(), false), 1)
	assert_eq(PowerLook.turn_for(Vector2.UP, true), 0)
	assert_eq(PowerLook.turn_for(Vector2.RIGHT, true), 1)
	assert_eq(PowerLook.turn_for(Vector2.LEFT, true), 3)


## Two players: what the friend does shows at the friend, not at the own player.
func test_a_friends_effects_are_his() -> void:
	MapFixture.add_player(_state, FEET + Vector2(60, 0), 2)
	_build()
	var friend: PlayerView = _fx.view_of(2)
	if not assert_true(friend != null and friend != _view):
		return
	_state.players[2].buffs[&"giant"] = 100
	_let_go(0.5)
	assert_eq(friend.visual.scale, Vector2(2, 2))
	assert_eq(_view.visual.scale, Vector2.ONE)
	_event(&"shadow_stepped", {"from": FEET + Vector2(60, 0), "position": FEET + Vector2(90, 0), "entity_id": 5}, 2)
	friend.update_view()
	assert_eq(friend._step_position(0.0), FEET + Vector2(90, 0), "there at once, not gliding")
	_event(&"attack_swung", {"aim": Vector2.RIGHT, "item": &"war_hammer", "style": &"slam", "ranged": false}, 2)
	_fx.update(_state, STEP)
	assert_true(friend.power._weapon.visible)
	assert_false(_view.power._weapon.visible)
	var numbers: int = _fx.feedback.numbers.entries().size()
	_fx._on_command_rejected(2, &"attack", WeaponFx.NO_CHARGE)
	assert_eq(_fx.feedback.numbers.entries().size(), numbers, "his empty staff is his business")
	_fx._on_command_rejected(1, &"attack", WeaponFx.NO_CHARGE)
	assert_eq(_fx.feedback.numbers.entries().size(), numbers + 1)


func test_a_trodden_bush_lies_flat_until_it_grows_back() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	MapFixture.set_node(_state, tile, &"berry_bush")
	_build()
	var world_view: WorldView = _fx.feedback.world_view
	assert_false(TroddenLook.apply(world_view, _state.world, tile))
	_state.world.node_state[tile] = WorldState.make_node_entry(0, true, 100)
	_state.world.node_state[tile][WorldState.KEY_STUMP_HITS] = 1
	world_view.set_node_visual(tile, WorldView.NODE_PICKED)
	assert_true(TroddenLook.apply(world_view, _state.world, tile))
	assert_eq(world_view.node_sprite(tile).scale.y, TroddenLook.FLAT)
	world_view.set_node_visual(tile, WorldView.NODE_NORMAL)
	assert_eq(world_view.node_sprite(tile).scale, Vector2.ONE)


# --- The hook's preview --------------------------------------------------------------

func test_the_preview_shows_what_the_hook_would_do() -> void:
	MapFixture.set_node(_state, Vector2i(17, 8), &"oak_tree")
	_build()
	_hold(&"grapple_hook")
	assert_true(GrapplePreview.is_wanted(_player))
	var center: Vector2 = Interaction.feet_center(FEET)
	var tree: Vector2 = WorldState.tile_center(Vector2i(17, 8))
	_fx.preview.update(_state, _player, FEET, FEET, tree + FEET - center, STEP)
	assert_true(_fx.preview.visible and _fx.preview.is_good(), "a tree holds: %s" % _fx.preview.plan.reason)
	_fx.preview.update(_state, _player, FEET, FEET, FEET + Vector2(-60, 0), GrapplePreview.PLAN_SECONDS)
	assert_true(_fx.preview.visible)
	assert_false(_fx.preview.is_good(), "nothing there")
	_hold(&"star_sword")
	assert_false(GrapplePreview.is_wanted(_player))


# --- HUD -----------------------------------------------------------------------------

func test_the_marks_of_a_staff() -> void:
	_hold(&"star_sword")
	assert_eq(ChargePips.charges_of(_player, 0)[1], 0, "no staff, no marks")
	_hold(&"fire_staff")
	var shots: int = ContentDB.item(&"fire_staff").charge_shots
	assert_eq(ChargePips.charges_of(_player, 0).slice(0, 2), [0, shots])
	_player.inventory.set_slot(1, ItemStack.new(&"mana_crystal", 1))
	assert_eq(ChargePips.charges_of(_player, 0).slice(0, 2), [shots, shots], "a crystal is ready")
	_player.inventory.get_slot(0).data[SpecialWeapons.KEY_CHARGES] = 3.0
	assert_eq(ChargePips.charges_of(_player, 0).slice(0, 2), [3, shots])


func test_an_empty_staff_shakes_its_slot_and_puts_it_back() -> void:
	var hotbar: Hotbar = Hotbar.new()
	var pips: ChargePips = ChargePips.new(hotbar)
	_nodes.append_array([pips, hotbar])
	pips.shake(2)
	pips.advance(0.02)
	assert_true(hotbar.slots[2].position.x != float(Hotbar.slot_x(2)))
	pips.advance(ChargePips.SHAKE_SECONDS)
	assert_eq(hotbar.slots[2].position.x, float(Hotbar.slot_x(2)))
	assert_false(pips.is_shaking())


func test_the_row_of_buffs() -> void:
	assert_eq(BuffRow.time_text(20 * 125), "2:05")
	assert_eq(BuffRow.time_text(20 * 42 - 5), "42")
	assert_eq(BuffRow.time_text(1), "1")
	var row: BuffRow = BuffRow.new()
	_nodes.append(row)
	_player.buffs = {&"speed": 900, &"giant": 60, &"luck": 400}
	row.set_buffs(Buffs.active(_player))
	assert_eq(row.count(), 3)
	assert_eq(row.entry(0), [&"buff_giant", "3", true], "what ends first comes first, and warns")
	assert_eq(row.entry(2), [&"buff_speed", "45", false])
	row.set_buffs([] as Array[Dictionary])
	assert_false(row.visible)


func test_every_buff_has_an_icon_and_a_colour() -> void:
	for id: StringName in ContentDB.buff_ids():
		assert_true(UiAssets.effect_icon(ContentDB.buff(id).icon) != null, String(id))
		assert_true(WeaponFx.BUFF_COLORS.has(id), String(id))
