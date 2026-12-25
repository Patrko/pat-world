extends TestCase
## ArtWarmup: every creature of the content is among the pictures it loads, and it ends.


func test_every_enemy_and_animal_is_loaded() -> void:
	var ids: Array[StringName] = ArtWarmup.sheet_ids()
	for id: StringName in ContentDB.enemy_ids():
		var def: EnemyDef = ContentDB.enemy(id)
		assert_true(ids.has(id if def.sprite.is_empty() else def.sprite), "enemy %s" % id)
	for id: StringName in ContentDB.animal_ids():
		assert_true(ids.has(ContentDB.animal(id).sprite), "animal %s" % id)
	for id: StringName in ids:
		assert_true(AnimatedCharacter.load_sheet(id) != null, "sheet %s" % id)


func test_it_comes_to_an_end() -> void:
	var warmup: ArtWarmup = ArtWarmup.new()
	var steps: int = 0
	while warmup.load_next() and steps < 1000:
		steps += 1
	assert_eq(steps, ArtWarmup.sheet_ids().size() + FxSheet.table_ids().size())
	warmup.free()
