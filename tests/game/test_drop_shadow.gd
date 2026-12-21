extends TestCase
## Task 23c: DropShadow (view-drawn ground shadows) — ellipse rows, sizes per owner,
## the shared texture, placement under the sprite (first child, at the feet, apart from
## the Visual's offsets and flash) and the fades it follows. No rendering.

const FRAME: float = 1.0 / 60.0


func _widths(size: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for run: Vector2i in DropShadow.rows(size):
		out.append(run.y - run.x)
	return out


# --- shape and texture ---

func test_ellipse_rows_are_solid_symmetric_and_inside_the_box() -> void:
	assert_eq(_widths(Vector2i(12, 4)), [8, 12, 12, 8] as Array[int], "character shadow")
	assert_eq(_widths(Vector2i(24, 6)), [14, 20, 24, 24, 20, 14] as Array[int], "troll shadow")
	for size: Vector2i in [Vector2i(8, 2), Vector2i(12, 4), Vector2i(14, 4), Vector2i(24, 6)]:
		var runs: Array[Vector2i] = DropShadow.rows(size)
		assert_eq(runs.size(), size.y)
		for i: int in runs.size():
			var run: Vector2i = runs[i]
			assert_true(run.x >= 0 and run.y <= size.x and run.y > run.x, "%s row %d inside" % [size, i])
			assert_eq(run.x, size.x - run.y, "%s row %d centred" % [size, i])
			assert_eq(run, runs[runs.size() - 1 - i], "%s top/bottom symmetric" % size)


func test_texture_is_ink_at_35_percent_shared_per_size() -> void:
	var tex: Texture2D = DropShadow.texture_for(Vector2i(12, 4))
	assert_true(tex == DropShadow.texture_for(Vector2i(12, 4)), "one texture per size")
	assert_eq(tex.get_size(), Vector2(12, 4))
	var image: Image = DropShadow.make_image(Vector2i(12, 4))
	var ink: Color = image.get_pixel(6, 1)
	assert_almost_eq(ink.a, 0.35, 0.01, "35 % alpha")
	assert_true(ink.r < 0.12 and ink.g < 0.08 and ink.b > ink.r and ink.b < 0.2, "INK #1a1230: %s" % ink)
	assert_eq(image.get_pixel(6, 0), image.get_pixel(6, 3), "solid: same colour on every row (no blur)")
	assert_almost_eq(image.get_pixel(0, 0).a, 0.0, 0.001, "corners clear")


func test_placement_whole_pixels_centred_on_the_feet() -> void:
	var shadow: DropShadow = DropShadow.create(Vector2i(12, 4))
	assert_eq(shadow.offset, Vector2(-6, -2), "rows -2..1, columns -6..5")
	assert_eq(shadow.position, Vector2.ZERO)
	assert_false(shadow.centered)
	shadow.set_size(Vector2i(24, 6))
	assert_eq(shadow.offset, Vector2(-12, -3))
	shadow.free()
	var item: DropShadow = DropShadow.create_behind(DropShadow.ITEM_SIZE, DropShadow.ITEM_OFFSET_Y)
	assert_true(item.show_behind_parent, "behind the icon")
	assert_eq(item.position, Vector2(0, DropShadow.ITEM_OFFSET_Y))
	item.free()


func test_sizes_per_owner() -> void:
	assert_eq(DropShadow.CHARACTER_SIZE, Vector2i(12, 4))
	assert_eq(DropShadow.enemy_size(ContentDB.enemy(&"slime").body_radius_px, false), Vector2i(12, 4))
	assert_eq(DropShadow.enemy_size(ContentDB.enemy(&"goblin").body_radius_px, false), Vector2i(12, 4))
	assert_eq(DropShadow.enemy_size(ContentDB.enemy(&"wolf").body_radius_px, false), Vector2i(14, 4))
	assert_eq(DropShadow.enemy_size(ContentDB.enemy(&"forest_troll").body_radius_px, false), Vector2i(24, 6))
	var bat: EnemyDef = ContentDB.enemy(&"cave_bat")
	var flying: Vector2i = DropShadow.enemy_size(bat.body_radius_px, true)
	var walking: Vector2i = DropShadow.enemy_size(bat.body_radius_px, false)
	assert_eq(flying, Vector2i(8, 2), "cave bat")
	assert_true(flying.x < walking.x and flying.y < walking.y, "flying shadows are smaller")
	var last: int = 0
	for r: float in [1.0, 3.0, 5.0, 8.0, 12.0, 20.0, 40.0]:
		var size: Vector2i = DropShadow.enemy_size(r, false)
		assert_eq(size.x % 2, 0, "even width (centred on x = 0) at r %f" % r)
		assert_true(size.x >= last, "grows with the radius")
		assert_true(size.x >= DropShadow.MIN_WIDTH and size.x <= DropShadow.MAX_WIDTH)
		assert_true(size.y >= DropShadow.MIN_HEIGHT and size.y <= DropShadow.MAX_HEIGHT)
		last = size.x


# --- owners ---

func test_player_shadow_under_the_visual_and_fading_with_it() -> void:
	var controller: PlayerController = PlayerController.new()
	var view: PlayerView = PlayerView.new()
	view.controller = controller
	controller.previous = Vector2(100, 100)
	controller.predicted = Vector2(100, 100)
	assert_true(view.get_child(0) == view.shadow, "first child: drawn under the sprite")
	assert_true(view.shadow.get_index() < view.visual.get_index())
	assert_eq(view.shadow.size, DropShadow.CHARACTER_SIZE)
	var player: PlayerState = PlayerState.new(1)
	view._update(FRAME, 0.0, player)
	assert_almost_eq(view.shadow.modulate.a, 1.0, 0.0001)
	view.play_hurt()
	assert_true(view.visual.is_flashing())
	assert_null(view.shadow.material, "the hit flash is the sprite's only")
	player.fainted = true
	view._update(FRAME, 0.0, player)
	assert_almost_eq(view.shadow.modulate.a, PlayerView.FAINTED_ALPHA, 0.0001, "faint fade")
	assert_almost_eq(view.shadow.modulate.a, view.visual.modulate.a, 0.0001)
	view.free()
	controller.free()


func test_enemy_shadow_sized_from_the_def_and_left_on_the_ground_by_the_death_rise() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 1)
	var wolf: EntityState = Enemies.spawn(state, &"wolf", Vector2(100, 100))
	var view: EnemyView = EnemyView.new()
	view.setup(wolf, 0)
	assert_true(view.get_child(0) == view.shadow, "under the sprite")
	assert_eq(view.shadow.size, Vector2i(14, 4))
	view.die()
	var seen_partial: bool = false
	for i: int in 24:
		view.update_visual(FRAME)
		assert_almost_eq(view.shadow.modulate.a, view.visual.modulate.a, 0.0001, "fades with the body")
		seen_partial = seen_partial or (view.visual.modulate.a > 0.05 and view.visual.modulate.a < 0.95)
	assert_true(seen_partial, "the fade was seen")
	assert_true(view.visual.position.y < 0.0, "the body rose")
	assert_eq(view.shadow.position, Vector2.ZERO, "the shadow stayed at the feet")
	view.free()
	var bat: EntityState = Enemies.spawn(state, &"cave_bat", Vector2(60, 60))
	var bat_view: EnemyView = EnemyView.new()
	bat_view.setup(bat, 0)
	assert_eq(bat_view.shadow.size, DropShadow.enemy_size(4.0, true), "flying: small shadow")
	bat_view.free()


func test_npc_shadow_follows_the_trader_fades_not_the_bob() -> void:
	var f: NpcFixture = NpcFixture.new()
	var npcs: NpcsView = NpcsView.new()
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(20, 20))
	npcs.on_trader_arrived(trader.id, Vector2i(20, 20))
	npcs.sync(f.state)
	var v: NpcView = npcs.view_of(trader.id)
	if assert_not_null(v):
		assert_true(v.get_child(0) == v.shadow, "under the sprite")
		assert_almost_eq(v.shadow.modulate.a, 0.0, 0.0001, "arrives invisible")
		for i: int in int(ceilf(NpcRules.ARRIVE_FADE_SECONDS * 0.5 / FRAME)):
			v.update_visual(FRAME)
		assert_almost_eq(v.shadow.modulate.a, v.visual.modulate.a, 0.0001, "fades in with the body")
		assert_true(v.shadow.modulate.a > 0.2 and v.shadow.modulate.a < 0.8)
		v.visual.position = Vector2(0, -1)
		assert_eq(v.shadow.position, Vector2.ZERO, "a bob moves the Visual only")
	npcs.free()


func test_ground_item_shadow_stays_on_the_ground_while_the_icon_hops() -> void:
	var state: GameState = GameState.new()
	var player: PlayerState = PlayerState.new(1)
	player.position = Vector2(400, 400)
	state.players[1] = player
	var view: GroundItemsView = GroundItemsView.new()
	view.sync(state)
	state.tick += 1
	var item: EntityState = GroundItems.spawn(state, &"wood", 1, Vector2(100, 100))
	view.sync(state)
	var sprite: Sprite2D = view.sprite_of(item.id)
	var shadow: DropShadow = sprite.get_child(0) as DropShadow
	if not assert_not_null(shadow):
		view.free()
		return
	assert_true(shadow.show_behind_parent, "drawn behind the icon")
	assert_eq(shadow.size, DropShadow.ITEM_SIZE)
	var rest: Vector2 = sprite.position + shadow.position
	view.animate(FeedbackRules.HOP_SECONDS * 0.5, Vector2(400, 400))
	assert_true(sprite.offset.y < -8.0, "the icon hops")
	assert_eq(sprite.position + shadow.position, rest, "the shadow does not")
	assert_eq(rest, Vector2(100, 100 + DropShadow.ITEM_OFFSET_Y))
	view.free()
