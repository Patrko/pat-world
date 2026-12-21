extends TestCase
## Task 23c: TargetOutline corner brackets — geometry, pulse, bounds of the target's
## sprite. Pure logic plus a node that is not in the tree (no rendering).


func _covers(rects: Array[Rect2i], p: Vector2i) -> bool:
	for r: Rect2i in rects:
		if r.has_point(p):
			return true
	return false


func test_brackets_are_four_1px_corners_of_arm_length_around_the_bounds() -> void:
	var size: Vector2i = Vector2i(16, 16)
	var rects: Array[Rect2i] = TargetOutline.bracket_rects(size)
	assert_eq(rects.size(), 8, "two arms per corner")
	var d: int = TargetOutline.GAP + 1
	for r: Rect2i in rects:
		assert_true((r.size.x == TargetOutline.ARM and r.size.y == 1) or (r.size.x == 1 and r.size.y == TargetOutline.ARM),
				"1 px thick, %d px long: %s" % [TargetOutline.ARM, r])
		assert_false(r.intersects(Rect2i(Vector2i(-TargetOutline.GAP, -TargetOutline.GAP),
				size + Vector2i.ONE * 2 * TargetOutline.GAP)), "clear of the bounds and the gap: %s" % r)
	# Corner pixels and arm ends.
	for corner: Vector2i in [Vector2i(-d, -d), Vector2i(15 + d, -d), Vector2i(-d, 15 + d), Vector2i(15 + d, 15 + d)]:
		assert_true(_covers(rects, corner), "corner %s" % corner)
	assert_true(_covers(rects, Vector2i(-d + TargetOutline.ARM - 1, -d)), "top-left arm end")
	assert_false(_covers(rects, Vector2i(-d + TargetOutline.ARM, -d)), "arm is ARM long")
	assert_true(_covers(rects, Vector2i(15 + d, 15 + d - TargetOutline.ARM + 1)), "bottom-right arm end")
	assert_false(_covers(rects, Vector2i(8, -d)), "open between the corners")


func test_brackets_mirror_and_grow_with_the_pulse() -> void:
	var size: Vector2i = Vector2i(32, 48)
	var rest: Array[Rect2i] = TargetOutline.bracket_rects(size, 0)
	var out: Array[Rect2i] = TargetOutline.bracket_rects(size, 1)
	for i: int in rest.size():
		var a: Rect2i = rest[i]
		var b: Rect2i = out[i]
		var dx: int = -1 if a.position.x < (size.x >> 1) else 1
		var dy: int = -1 if a.position.y < (size.y >> 1) else 1
		assert_eq(b.position, a.position + Vector2i(dx, dy), "pulse moves each arm 1 px out")
		assert_eq(b.size, a.size)
	# Left/right mirror: a pixel at x maps to size.x - 1 - x.
	for r: Rect2i in rest:
		var mirrored: Rect2i = Rect2i(size.x - r.end.x, r.position.y, r.size.x, r.size.y)
		assert_true(rest.has(mirrored), "mirror of %s" % r)


func test_pulse_is_whole_pixels_in_and_out() -> void:
	assert_eq(TargetOutline.pulse_at(0.0), 0)
	assert_eq(TargetOutline.pulse_at(TargetOutline.PULSE_SECONDS * 0.25), 0)
	assert_eq(TargetOutline.pulse_at(TargetOutline.PULSE_SECONDS * 0.75), TargetOutline.PULSE_PX)
	assert_eq(TargetOutline.pulse_at(TargetOutline.PULSE_SECONDS * 1.25), 0, "repeats")
	assert_eq(TargetOutline.PULSE_PX, 1, "gentle")


func test_node_shows_rects_and_tiles_unshaded_above_the_world() -> void:
	var outline: TargetOutline = TargetOutline.new()
	assert_false(outline.visible)
	assert_eq(outline.z_index, TargetOutline.Z_INDEX)
	var mat: CanvasItemMaterial = outline.material as CanvasItemMaterial
	if assert_not_null(mat):
		assert_eq(mat.light_mode, CanvasItemMaterial.LIGHT_MODE_UNSHADED, "reads at night")
	outline.show_rect(Rect2i(40, 32, 30, 47))
	assert_true(outline.visible)
	assert_eq(outline.position, Vector2(40, 32))
	assert_eq(outline.bounds_size(), Vector2i(30, 47))
	outline.show_tile(Vector2i(3, 2))
	assert_eq(outline.position, Vector2(48, 32))
	assert_eq(outline.bounds_size(), Vector2i(16, 16))
	assert_eq(TargetOutline.COLOR, Color("fff6e0"), "CREAM")
	assert_eq(TargetOutline.SHADOW_COLOR, Color("0e0a1c"), "UI_EDGE")
	outline.free()


func test_art_on_tile_stands_bottom_centre() -> void:
	# A 32x48 tree frame whose art fills x 2..29, y 1..46 on tile (3, 4).
	var bounds: Rect2i = TargetOutline.art_on_tile(Vector2i(3, 4), Vector2i(32, 48), Rect2i(2, 1, 28, 46))
	assert_eq(bounds, Rect2i(3 * 16 + 8 - 16 + 2, 5 * 16 - 48 + 1, 28, 46))
	# A 16x16 frame on tile (0, 0) whose art is the whole frame: the tile.
	assert_eq(TargetOutline.art_on_tile(Vector2i.ZERO, Vector2i(16, 16), Rect2i(0, 0, 16, 16)), Rect2i(0, 0, 16, 16))


func test_target_bounds_of_sprites_and_fallbacks() -> void:
	var nothing: Dictionary = {"tile": Vector2i(2, 3), "kind": Interaction.KIND_NONE, "id": &""}
	assert_eq(TargetOutline.target_bounds(nothing, null), Rect2i(32, 48, 16, 16), "no view: the tile")
	var state: GameState = MapFixture.grass_state(12, 12, 1)
	var world: WorldView = (load("res://src/game/world/world_view.tscn") as PackedScene).instantiate() as WorldView
	MapFixture.set_node(state, Vector2i(4, 5), &"oak_tree")
	world.build_world(state.world)
	var tree: Sprite2D = world.node_sprite(Vector2i(4, 5))
	if assert_not_null(tree, "oak sprite"):
		var target: Dictionary = {"tile": Vector2i(4, 5), "kind": Interaction.KIND_NODE, "id": &"oak_tree"}
		var bounds: Rect2i = TargetOutline.target_bounds(target, world)
		var tile_rect: Rect2i = Rect2i(64, 80, 16, 16)
		assert_true(bounds.encloses(tile_rect), "covers the tile")
		var frame: Vector2i = TargetOutline.frame_size(tree)
		assert_true(bounds.size.y > 16, "the whole tree, taller than its tile: %s" % bounds)
		assert_true(bounds.end.y == tile_rect.end.y, "stands on the tile's bottom edge")
		assert_true(bounds.size.y <= frame.y and bounds.size.x <= maxi(frame.x, 16), "within the frame")
	var empty: Dictionary = {"tile": Vector2i(1, 1), "kind": Interaction.KIND_STRUCTURE, "id": &"chest"}
	assert_eq(TargetOutline.target_bounds(empty, world), Rect2i(16, 16, 16, 16), "no sprite: the tile")
	world.free()
