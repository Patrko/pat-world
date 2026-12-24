extends TestCase
## FxSheet and FxStrip: every effect of fx/fx.json and the older 16x16 strips, with cell,
## anchor, frames, loop and speed.


func test_every_effect_of_the_table_loads_and_fits_its_picture() -> void:
	var ids: Array[StringName] = FxSheet.table_ids()
	assert_true(ids.size() >= 68, "%d effects" % ids.size())
	for id: StringName in ids:
		var sheet: FxSheet = FxSheet.of(id)
		if assert_not_null(sheet, String(id)):
			var picture: Rect2 = Rect2(Vector2.ZERO, sheet.texture.get_size())
			assert_true(picture.encloses(sheet.region(sheet.frames - 1)), "%s: last frame" % id)
			assert_eq(Vector2i(picture.size), sheet.cell * Vector2i(sheet.columns, sheet.rows()), "%s: whole picture" % id)


func test_an_older_strip_is_one_row_of_16_px_cells() -> void:
	var sheet: FxSheet = FxSheet.of(&"dust_puff")
	assert_eq(sheet.cell, Vector2i(16, 16))
	assert_eq(sheet.anchor, Vector2i(8, 8))
	assert_eq(sheet.frames, FxStrip.frame_count(&"dust_puff"))
	assert_eq(sheet.region(1), Rect2(16, 0, 16, 16))


func test_loops_go_round_and_the_others_stay_on_the_last_frame() -> void:
	var burning: FxSheet = FxSheet.of(&"status_burning")
	assert_true(burning.loop)
	assert_eq(burning.frame_at(burning.seconds() + 0.001), 0)
	var blast: FxSheet = FxSheet.of(&"explosion")
	assert_false(blast.loop)
	assert_eq(blast.frame_at(blast.seconds() + 5.0), blast.frames - 1)
	assert_eq(FxSheet.of(&"crater").frame_named(&"cold"), 1)


func test_a_big_effect_plays_once_on_its_anchor() -> void:
	var parent: Node2D = Node2D.new()
	var blast: FxStrip = FxStrip.spawn(parent, &"explosion", Vector2(50, 40))
	assert_eq(blast.hframes, 8)
	assert_eq(blast.offset, Vector2(-42, -42))
	assert_eq(blast.fps, FxSheet.of(&"explosion").fps)
	assert_true(blast.advance(0.1))
	assert_false(blast.advance(5.0), "over")
	parent.free()


func test_a_sheet_of_several_rows() -> void:
	var cone: FxSheet = FxSheet.of(&"warning_cone")
	assert_true(cone.rows() > 1)
	var sprite: Sprite2D = Sprite2D.new()
	cone.apply_to(sprite)
	assert_eq(sprite.hframes * sprite.vframes, cone.frames)
	assert_eq(sprite.offset, -Vector2(cone.anchor))
	sprite.free()
