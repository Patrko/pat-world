extends TestCase
## Task 14 world feedback, without rendering (nodes not in the tree, frames driven by
## hand): chip / depletion choice per node and drop type, whole-pixel curves, the crop
## ripple stagger, magnet and hop math, gain lines, and pool reuse (ChipParticles,
## SpriteEffects, FxSprites), plus GroundItemsView's hop, magnet and pickup hand-off.


# --- Effect selection ---

func test_hit_chips_follow_tool_and_drops() -> void:
	var cases: Dictionary = {
		&"oak_tree": [FeedbackRules.CHIP_WOOD, FeedbackRules.CHIP_LEAF],
		&"pine_tree": [FeedbackRules.CHIP_WOOD, FeedbackRules.CHIP_LEAF],
		&"rock": [FeedbackRules.CHIP_STONE],
		&"copper_rock": [FeedbackRules.CHIP_STONE, FeedbackRules.CHIP_COPPER],
		&"iron_rock": [FeedbackRules.CHIP_STONE, FeedbackRules.CHIP_IRON],
		&"berry_bush": [FeedbackRules.CHIP_LEAF, FeedbackRules.CHIP_BERRY],
		&"fiber_grass": [FeedbackRules.CHIP_GRASS],
		&"clay": [FeedbackRules.CHIP_CLAY],
	}
	for id: StringName in cases:
		var def: NodeDef = ContentDB.node(id)
		assert_not_null(def, "node %s exists" % id)
		var got: Array[StringName] = FeedbackRules.hit_chips(def)
		var want: Array = cases[id]
		assert_eq(got.size(), want.size(), "%s chip count" % id)
		for i: int in mini(got.size(), want.size()):
			assert_eq(got[i], want[i], "%s chip %d" % [id, i])
	assert_eq(FeedbackRules.hit_chips(null)[0], FeedbackRules.CHIP_LEAF, "unknown node: leaves")


func test_deplete_style_per_node() -> void:
	var cases: Dictionary = {
		&"oak_tree": FeedbackRules.DEPLETE_FELL, &"pine_tree": FeedbackRules.DEPLETE_FELL,
		&"rock": FeedbackRules.DEPLETE_CRUMBLE, &"iron_rock": FeedbackRules.DEPLETE_CRUMBLE,
		&"berry_bush": FeedbackRules.DEPLETE_PICK,
		&"fiber_grass": FeedbackRules.DEPLETE_POOF, &"clay": FeedbackRules.DEPLETE_POOF,
	}
	for id: StringName in cases:
		assert_eq(FeedbackRules.deplete_style(ContentDB.node(id)), cases[id], "%s" % id)
	var fell: Array[StringName] = FeedbackRules.deplete_chips(ContentDB.node(&"oak_tree"))
	assert_eq(fell[0], FeedbackRules.CHIP_LEAF, "a falling tree sheds leaves first")
	assert_eq(FeedbackRules.deplete_chips(ContentDB.node(&"rock"))[0], FeedbackRules.CHIP_STONE)


func test_every_node_has_art_for_its_ghost() -> void:
	for id: StringName in [&"oak_tree", &"pine_tree", &"rock", &"copper_rock", &"iron_rock", &"berry_bush",
			&"fiber_grass", &"clay"]:
		assert_true(WorldView.NODE_ART.has(id), "%s has node art" % id)
	for kind: StringName in WorldFeedback.CHIP_ART:
		assert_true(ResourceLoader.exists(str(WorldFeedback.CHIP_ART[kind])), "chip art %s" % kind)
	for id: StringName in [WorldFeedback.DUST_FX, WorldFeedback.SPLASH_FX, FxSprites.ARRIVAL_FX]:
		assert_true(FxStrip.frame_count(id) > 0, "fx strip %s" % id)


# --- Curves ---

func test_wobble_is_whole_pixels_away_first_and_ends_at_zero() -> void:
	assert_eq(FeedbackRules.wobble_px(0.0, 1), 2, "first push away (right)")
	assert_eq(FeedbackRules.wobble_px(0.0, -1), -2, "first push away (left)")
	var last_abs: int = 99
	var t: float = 0.0
	while t < FeedbackRules.wobble_seconds():
		var w: int = FeedbackRules.wobble_px(t, 1)
		assert_true(absi(w) <= 2, "at most 2 px")
		assert_true(absi(w) <= last_abs, "decays (%d after %d)" % [w, last_abs])
		last_abs = absi(w)
		t += FeedbackRules.STEP_SECONDS
	assert_almost_eq(FeedbackRules.wobble_seconds(), 0.2, 0.001, "~0.2 s")
	assert_eq(FeedbackRules.wobble_px(0.25, 1), 0, "still after")
	assert_true(absi(FeedbackRules.wobble_px(0.0, 1, false)) == 1, "weak wobble is 1 px")


func test_pop_scale_keys() -> void:
	assert_almost_eq(FeedbackRules.pop_scale(0.0), 0.6, 0.001)
	assert_almost_eq(FeedbackRules.pop_scale(0.1), 1.1, 0.001)
	assert_almost_eq(FeedbackRules.pop_scale(0.2), 1.0, 0.001)
	assert_almost_eq(FeedbackRules.pop_scale(5.0), 1.0, 0.001)
	assert_eq(FeedbackRules.pop_scale(0.01), FeedbackRules.pop_scale(0.03), "stepped at 30 Hz")
	assert_eq(FeedbackRules.place_scale(1.0), Vector2.ONE, "placement settles")
	var squash: Vector2 = FeedbackRules.place_scale(0.0)
	assert_true(squash.x > 1.0 and squash.y < 1.0, "starts squashed")


func test_pixel_rect_keeps_bottom_and_centre_parity() -> void:
	var base: Rect2i = Rect2i(-8, -32, 16, 32)
	for s: float in [0.6, 0.73, 1.0, 1.1, 1.3]:
		var r: Rect2i = FeedbackRules.pixel_rect(base, Vector2(s, s))
		assert_eq(r.end.y, base.end.y, "bottom stays at %s" % s)
		assert_eq(r.size.x % 2, 0, "even width stays even at %s" % s)
		assert_eq(r.position.x * 2 + r.size.x, base.position.x * 2 + base.size.x, "centred at %s" % s)
	var odd: Rect2i = FeedbackRules.pixel_rect(Rect2i(0, -15, 15, 15), Vector2(0.8, 0.8))
	assert_eq(odd.size.x % 2, 1, "odd width stays odd")
	var tiny: Rect2i = FeedbackRules.pixel_rect(base, Vector2(0.0, 0.0))
	assert_true(tiny.size.x >= 2 and tiny.size.y >= 1, "never empty")
	assert_eq(FeedbackRules.nudge_rect(base, false), Rect2i(-8, -31, 16, 31), "1 px squash")
	assert_eq(FeedbackRules.nudge_rect(base, true), Rect2i(-8, -33, 16, 33), "1 px stretch")


func test_fell_and_harvest_poses() -> void:
	var base: Rect2i = Rect2i(-8, -32, 16, 32)
	var end: Rect2i = FeedbackRules.fell_rect(base, FeedbackRules.FELL_SECONDS, 1)
	assert_true(end.size.y < base.size.y / 2, "squashed down")
	assert_eq(end.end.y, base.end.y, "on the ground")
	assert_eq(end.position.x - base.position.x, FeedbackRules.FELL_LEAN_PX, "leans away")
	assert_eq(FeedbackRules.fell_rect(base, FeedbackRules.FELL_SECONDS, -1).position.x - base.position.x,
			-FeedbackRules.FELL_LEAN_PX, "the other way")
	assert_eq(FeedbackRules.fell_alpha(0.0), 1.0)
	assert_almost_eq(FeedbackRules.fell_alpha(FeedbackRules.FELL_SECONDS), 0.0, 0.001, "faded to the stump")
	var crop: Rect2i = Rect2i(-8, 0, 16, 16)
	var mid: Rect2i = FeedbackRules.harvest_rect(crop, FeedbackRules.HARVEST_SECONDS * 0.5)
	assert_true(mid.end.y < crop.end.y, "rises")
	assert_eq(FeedbackRules.shrink_rect(crop, FeedbackRules.SHRINK_SECONDS).size, Vector2i(2, 1), "shrunk out")


# --- Stagger, screen, magnet, hop, fly ---

func test_stagger_ripples_by_ring_and_caps() -> void:
	var origin: Vector2i = Vector2i(50, 50)
	assert_eq(FeedbackRules.stagger_delay(origin, origin), 0.0, "player's tile pops at once")
	assert_almost_eq(FeedbackRules.stagger_delay(origin + Vector2i(1, -1), origin),
			FeedbackRules.STAGGER_SECONDS_PER_RING, 0.0001, "ring 1")
	assert_almost_eq(FeedbackRules.stagger_delay(origin + Vector2i(-3, 2), origin),
			3.0 * FeedbackRules.STAGGER_SECONDS_PER_RING, 0.0001, "ring 3 (Chebyshev)")
	assert_eq(FeedbackRules.stagger_delay(origin + Vector2i(2, 0), origin),
			FeedbackRules.stagger_delay(origin + Vector2i(0, -2), origin), "same ring, same delay")
	assert_eq(FeedbackRules.stagger_delay(origin + Vector2i(200, 0), origin), FeedbackRules.STAGGER_MAX_SECONDS, "capped")
	var prev: float = -1.0
	for d: int in 20:
		var delay: float = FeedbackRules.stagger_delay(origin + Vector2i(d, 0), origin)
		assert_true(delay >= prev, "never earlier further out")
		prev = delay


func test_tile_on_screen() -> void:
	var view: Rect2 = Rect2(Vector2(160, 160), Vector2(480, 270))
	assert_true(FeedbackRules.tile_on_screen(Vector2i(20, 15), view))
	assert_true(FeedbackRules.tile_on_screen(Vector2i(9, 15), view), "inside the margin")
	assert_false(FeedbackRules.tile_on_screen(Vector2i(2, 15), view), "far left")
	assert_false(FeedbackRules.tile_on_screen(Vector2i(20, 40), view), "far below")


func test_magnet_math() -> void:
	var feet: Vector2 = Vector2(100, 100)
	assert_eq(FeedbackRules.magnet_offset(Vector2(130, 100), feet), Vector2.ZERO, "outside 24 px: no pull")
	assert_eq(FeedbackRules.magnet_offset(Vector2(124, 100), feet), Vector2.ZERO, "at the radius: none")
	var near: Vector2 = FeedbackRules.magnet_offset(Vector2(120, 100), feet)
	assert_true(near.x < 0.0 and is_zero_approx(near.y), "toward the feet")
	var closer: Vector2 = FeedbackRules.magnet_offset(Vector2(112, 100), feet)
	assert_true(closer.length() > near.length(), "stronger closer in")
	assert_almost_eq(closer.length(), 12.0 * FeedbackRules.MAGNET_PULL, 0.001, "pull share at the pickup radius")
	for d: float in [1.0, 5.0, 11.0, 17.0, 23.0]:
		var off: Vector2 = FeedbackRules.magnet_offset(feet + Vector2(0, d), feet)
		assert_true(off.length() < d, "never reaches the feet (%s px)" % d)
	assert_eq(FeedbackRules.magnet_offset(feet, feet), Vector2.ZERO, "on the feet: nothing")
	var one: Vector2 = FeedbackRules.ease_toward(Vector2.ZERO, Vector2(10, 0), 0.1)
	var two: Vector2 = FeedbackRules.ease_toward(FeedbackRules.ease_toward(Vector2.ZERO, Vector2(10, 0), 0.05),
			Vector2(10, 0), 0.05)
	assert_almost_eq(one.x, two.x, 0.001, "easing does not depend on the frame rate")


func test_hop_and_fly_path() -> void:
	assert_eq(FeedbackRules.hop_px(0.0), 0, "starts on the ground")
	assert_eq(FeedbackRules.hop_px(FeedbackRules.HOP_SECONDS * 0.5), 6, "6 px at the top")
	assert_eq(FeedbackRules.hop_px(FeedbackRules.HOP_SECONDS), 0, "lands")
	assert_eq(FeedbackRules.hop_px(-1.0), 0, "no hop")
	var from: Vector2 = Vector2(10, 50)
	var to: Vector2 = Vector2(60, 40)
	assert_eq(FeedbackRules.fly_point(from, to, 0.0), from)
	assert_eq(FeedbackRules.fly_point(from, to, 1.0), to)
	var mid: Vector2 = FeedbackRules.fly_point(from, to, 0.7)
	assert_eq(mid, mid.round(), "whole pixels")
	assert_true(mid.y < from.lerp(to, 0.49).y - 3.0, "arcs above the straight line")


func test_gain_lines_and_inventory_fit() -> void:
	var lines: Array[String] = FeedbackRules.gain_lines({"wheat_seeds": 1, "wheat": 3, "stone": 0})
	assert_eq(lines.size(), 2, "zero counts left out")
	assert_eq(lines[0], "+3 %s" % ContentDB.item(&"wheat").display_name, "largest first, display name")
	var many: Array[String] = FeedbackRules.gain_lines({"wood": 1, "stone": 1, "fiber": 1, "clay": 1})
	assert_eq(many.size(), FeedbackRules.MAX_GAIN_LINES, "capped")
	var inv: Inventory = Inventory.new(2)
	assert_true(FeedbackRules.inventory_fits(inv, &"wood"))
	inv.set_slot(0, ItemStack.new(&"stone", Inventory.max_stack_of(&"stone")))
	inv.set_slot(1, ItemStack.new(&"wood", 1))
	assert_true(FeedbackRules.inventory_fits(inv, &"wood"), "stack has room")
	assert_false(FeedbackRules.inventory_fits(inv, &"stone"), "full stack, no free slot")
	assert_false(FeedbackRules.inventory_fits(inv, &"fiber"), "no free slot")


# --- Pools ---

func test_chip_pool_reuses_slots_and_never_grows() -> void:
	var chips: ChipParticles = ChipParticles.new(8)
	for i: int in 12:
		chips.spawn(Vector2(i, 0), Vector2(10, -40), 0.3, 300.0, 4.0, Color.WHITE)
	assert_eq(chips.alive, 8, "capped at the capacity")
	assert_eq(chips.capacity, 8)
	chips.advance(0.31)
	assert_eq(chips.alive, 0, "all done after their life")
	var slot: int = chips.spawn(Vector2.ZERO, Vector2.ZERO, 1.0, 300.0, 4.0, Color.WHITE)
	assert_true(slot >= 0 and slot < 8, "a freed slot is reused")
	assert_eq(chips.alive, 1)
	for i: int in 60:
		chips.advance(1.0 / 60.0)
	assert_true(chips.is_alive(slot), "still resting")
	assert_almost_eq(chips.position_of(slot).y, 4.0, 0.001, "landed on its floor")
	chips.free()


func _sprite(size: Vector2i, offset: Vector2) -> Sprite2D:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var s: Sprite2D = Sprite2D.new()
	s.centered = false
	s.texture = ImageTexture.create_from_image(image)
	s.offset = offset
	return s


func test_sprite_effects_wobble_restores_and_pop_keeps_bottom() -> void:
	var tree: Sprite2D = _sprite(Vector2i(16, 32), Vector2(-8, -32))
	var crop: Sprite2D = _sprite(Vector2i(16, 16), Vector2(-8, 0))
	var sprites: Dictionary = {SpriteEffects.TARGET_NODE: tree, SpriteEffects.TARGET_CROP: crop}
	var fx: SpriteEffects = SpriteEffects.new(func(target: int, _tile: Vector2i) -> Sprite2D:
		return sprites.get(target, null))
	fx.start(SpriteEffects.TARGET_NODE, Vector2i(3, 3), SpriteEffects.FX_WOBBLE, 0.0, -1)
	fx.advance(0.0)
	assert_eq(tree.offset, Vector2(-10, -32), "pushed 2 px away (left)")
	for i: int in 20:
		fx.advance(1.0 / 60.0)
	assert_eq(tree.offset, Vector2(-8, -32), "back in place")
	assert_eq(fx.active_count(), 0)
	fx.start(SpriteEffects.TARGET_CROP, Vector2i(1, 1), SpriteEffects.FX_POP)
	fx.advance(0.0)
	var drawn_bottom: float = (crop.offset.y + 16.0) * crop.scale.y
	assert_almost_eq(drawn_bottom, 16.0, 0.001, "bottom stays while popping")
	assert_almost_eq(16.0 * crop.scale.y, roundf(16.0 * crop.scale.y), 0.001, "whole-pixel height")
	for i: int in 20:
		fx.advance(1.0 / 60.0)
	assert_eq(crop.scale, Vector2.ONE)
	assert_eq(crop.offset, Vector2(-8, 0))
	tree.free()
	crop.free()


func test_sprite_effects_abort_on_texture_swap_and_hold_frame() -> void:
	var tree: Sprite2D = _sprite(Vector2i(16, 32), Vector2(-8, -32))
	var fx: SpriteEffects = SpriteEffects.new(func(_target: int, _tile: Vector2i) -> Sprite2D: return tree)
	fx.start(SpriteEffects.TARGET_NODE, Vector2i.ZERO, SpriteEffects.FX_POP)
	fx.advance(0.0)
	var stump: Sprite2D = _sprite(Vector2i(16, 16), Vector2(-8, -16))
	tree.texture = stump.texture
	tree.offset = stump.offset
	fx.advance(1.0 / 60.0)
	assert_eq(fx.active_count(), 0, "ends when WorldView re-textures the sprite")
	assert_eq(tree.scale, Vector2.ONE)
	assert_eq(tree.offset, Vector2(-8, -16), "WorldView's offset kept")
	tree.hframes = 4
	tree.frame = 2
	fx.start(SpriteEffects.TARGET_CROP, Vector2i.ZERO, SpriteEffects.FX_POP, 0.1, 1, 1, 2)
	fx.advance(0.05)
	assert_eq(tree.frame, 1, "old frame held while delayed")
	fx.advance(0.06)
	assert_eq(tree.frame, 2, "new frame when it pops")
	tree.free()
	stump.free()


func test_sprite_effects_pool_replaces_and_reuses_oldest() -> void:
	var s: Sprite2D = _sprite(Vector2i(16, 16), Vector2(-8, -16))
	var fx: SpriteEffects = SpriteEffects.new(func(_target: int, _tile: Vector2i) -> Sprite2D: return s, 3)
	var first: SpriteEffects.Effect = fx.start(SpriteEffects.TARGET_NODE, Vector2i(0, 0), SpriteEffects.FX_POP)
	assert_eq(fx.start(SpriteEffects.TARGET_NODE, Vector2i(0, 0), SpriteEffects.FX_WOBBLE), first,
			"same target: same record")
	assert_eq(fx.active_count(), 1)
	fx.start(SpriteEffects.TARGET_NODE, Vector2i(1, 0), SpriteEffects.FX_POP)
	fx.start(SpriteEffects.TARGET_NODE, Vector2i(2, 0), SpriteEffects.FX_POP)
	var fourth: SpriteEffects.Effect = fx.start(SpriteEffects.TARGET_NODE, Vector2i(3, 0), SpriteEffects.FX_POP)
	assert_eq(fx.active_count(), 3, "capacity kept")
	assert_eq(fourth, first, "the oldest record was reused")
	assert_null(fx.effect_on(SpriteEffects.TARGET_NODE, Vector2i(0, 0)))
	s.free()


func test_fx_sprites_pool_strips_flyers_and_ghosts() -> void:
	var parent: Node2D = Node2D.new()
	var pool: FxSprites = FxSprites.new(parent, 3)
	assert_eq(parent.get_child_count(), 3, "sprites made once")
	for i: int in 5:
		pool.strip(&"dust_puff", Vector2(i, 0))
	assert_eq(pool.active_count(), 3, "full pool reuses")
	assert_eq(parent.get_child_count(), 3, "no new sprites")
	pool.advance(1.0)
	assert_eq(pool.active_count(), 0, "strips end after their frames")
	pool.target_point = func() -> Vector2: return Vector2(40, 0)
	var icon: Texture2D = UiAssets.item_icon(ContentDB.item(&"wood").icon)
	var flyer: FxSprites.Fx = pool.fly(icon, Vector2.ZERO, 0.1)
	assert_false(flyer.sprite.visible, "hidden while delayed")
	pool.advance(0.15)
	assert_true(flyer.sprite.visible)
	pool.advance(FeedbackRules.FLY_SECONDS)
	assert_eq(pool.active_count(), 1, "arrived: only the sparkle at the target")
	var sparkle: FxSprites.Fx = null
	for f: FxSprites.Fx in pool.records():
		if f.active:
			sparkle = f
	assert_eq(sparkle.kind, FxSprites.STRIP, "the flyer's record became the sparkle")
	assert_eq(sparkle.sprite.position, Vector2(40, 0))
	pool.advance(1.0)
	var tree: Texture2D = load(str(WorldView.NODE_ART[&"oak_tree"])) as Texture2D
	# Placed like WorldView places it: bottom-centre on the tile (whatever the art size).
	var size: Vector2i = Vector2i(tree.get_size())
	var offset: Vector2i = Vector2i(-(size.x >> 1), -size.y)
	var ghost: FxSprites.Fx = pool.ghost(FxSprites.GHOST_FALL, tree, 1, 0, Vector2(8, 16), Vector2(offset), 1)
	assert_eq(ghost.base_rect, Rect2i(offset, size))
	pool.advance(FeedbackRules.FELL_SECONDS * 0.5)
	assert_true(ghost.sprite.scale.y < 1.0, "squashing")
	pool.advance(FeedbackRules.FELL_SECONDS)
	assert_false(ghost.sprite.visible, "gone once faded")
	parent.free()


# --- GroundItemsView ---

func _items_state() -> GameState:
	var state: GameState = GameState.new()
	var player: PlayerState = PlayerState.new(1)
	player.position = Vector2(100, 100)
	state.players[1] = player
	return state


func test_ground_items_hop_only_after_the_first_sync() -> void:
	var state: GameState = _items_state()
	var view: GroundItemsView = GroundItemsView.new()
	var old: EntityState = GroundItems.spawn(state, &"wood", 1, Vector2(300, 100))
	view.sync(state)
	state.tick += 1
	var fresh: EntityState = GroundItems.spawn(state, &"stone", 1, Vector2(340, 100))
	view.sync(state)
	view.animate(FeedbackRules.HOP_SECONDS * 0.5, Interaction.feet_center(state.players[1].position))
	var old_y: float = view.sprite_of(old.id).offset.y
	var new_y: float = view.sprite_of(fresh.id).offset.y
	assert_true(old_y >= -9.0, "loaded items do not hop")
	assert_true(new_y <= -8.0 - 5.0, "new items hop up")
	view.animate(FeedbackRules.HOP_SECONDS, Vector2.ZERO)
	assert_true(view.sprite_of(fresh.id).offset.y >= -9.0, "landed")
	view.free()


func test_ground_items_magnet_and_pickup_hand_off() -> void:
	var state: GameState = _items_state()
	var feet: Vector2 = Interaction.feet_center(state.players[1].position)
	var view: GroundItemsView = GroundItemsView.new()
	var near: EntityState = GroundItems.spawn(state, &"wood", 2, feet + Vector2(16, 0))
	var blocked: EntityState = GroundItems.spawn(state, &"stone", 1, feet + Vector2(-16, 0), 1)
	var far: EntityState = GroundItems.spawn(state, &"fiber", 1, feet + Vector2(0, 60))
	view.sync(state)
	for i: int in 30:
		view.animate(1.0 / 60.0, feet)
	var pulled: Vector2 = view.sprite_of(near.id).position
	assert_true(pulled.x < near.position.x, "pickable item pulled toward the feet")
	assert_eq(pulled, pulled.round(), "whole pixels")
	assert_eq(view.sprite_of(blocked.id).position, blocked.position, "dropper delay: no pull")
	assert_eq(view.sprite_of(far.id).position, far.position, "out of range: no pull")
	var got: Array[StringName] = []
	view.picked_up.connect(func(id: StringName, _at: Vector2, _tex: Texture2D) -> void: got.append(id))
	state.entities.erase(near.id)
	state.entities.erase(far.id)
	view.note_pickup({"wood": 2})
	state.tick += 1
	view.sync(state)
	assert_eq(got.size(), 1, "one icon flies")
	assert_eq(got[0], &"wood", "the picked-up one; the despawned far item just goes")
	assert_eq(view.count(), 1)
	view.free()


func test_tree_leaf_bursts_start_inside_the_canopy() -> void:
	assert_eq(WorldFeedback.canopy_y(37), -16, "oak 32x37")
	assert_eq(WorldFeedback.canopy_y(34), -14, "pine 24x34")
	for id: StringName in [&"oak_tree", &"pine_tree"]:
		var tex: Texture2D = load(str(WorldView.NODE_ART[id])) as Texture2D
		var h: int = int(tex.get_height())
		var y: int = WorldFeedback.canopy_y(h)
		# Sprite spans tile-centre-relative 8 - h .. 8; the canopy is its upper part.
		assert_true(y > 8 - h and y < 8 - (h >> 1), "%s burst inside the upper half: %d (height %d)" % [id, y, h])
