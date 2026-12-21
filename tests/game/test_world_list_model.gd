extends TestCase
## WorldListModel (task 21): Load World rows from SaveStore.list_worlds() entries
## (order, labels, broken saves), the Continue row and the time texts.

# 2026-03-04 05:06:00 UTC and one day later.
const T1: int = 1772600760
const T2: int = T1 + 86400


static func _entry(slug: String, world_name: String, saved: int, day: int = 1, played: int = 0) -> Dictionary:
	return {"slug": slug, "world_name": world_name, "seed": 1, "day": day, "played_ticks": played,
			"created": saved, "saved": saved, "version": 1, "error": ""}


static func _slugs(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in rows:
		out.append(str(r["slug"]))
	return out


func test_newest_saved_first_unknown_last_ties_by_name() -> void:
	var worlds: Array[Dictionary] = [
		_entry("old", "Old", T1),
		{"slug": "broken", "error": "unreadable save (bad JSON)"},
		_entry("new", "New", T2),
		_entry("b", "beta", T1),
		_entry("a", "Alpha", T1),
	]
	var rows: Array[Dictionary] = WorldListModel.rows(worlds, 0)
	assert_eq(_slugs(rows), ["new", "a", "b", "old", "broken"] as Array[String],
			"by saved time, then name (any case); no saved time last")


func test_row_labels() -> void:
	# 3 h 7 min 59 s of play.
	var played: int = (3 * 3600 + 7 * 60 + 59) * ClockState.TICKS_PER_SECOND
	var r: Dictionary = WorldListModel.row(_entry("w", "  My World ", T1, 12, played), 0)
	assert_eq(r["name"], "My World")
	assert_false(r["broken"])
	assert_eq(r["error"], "")
	assert_eq(r["day"], "Day 12")
	assert_eq(r["played"], "3:07")
	assert_eq(r["saved"], "Saved 2026-03-04 05:06")
	assert_eq(WorldListModel.row(_entry("w", "W", T1), 120)["saved"], "Saved 2026-03-04 07:06",
			"local time: bias in minutes east of UTC")


func test_broken_save_row() -> void:
	var r: Dictionary = WorldListModel.row({"slug": "bad-one", "error": "save is from a newer version (9)"}, 0)
	assert_true(r["broken"])
	assert_eq(r["name"], "bad-one", "no name: the folder name")
	assert_eq(r["error"], "Save is from a newer version (9)", "first letter capitalized")
	assert_eq(r["day"], "")
	assert_eq(r["played"], "")
	assert_eq(r["saved"], "", "unknown time")
	var named: Dictionary = WorldListModel.row(_entry("x", "Named", T1), 0)
	named.merge({"error": "corrupt world data"}, true)
	assert_true(WorldListModel.row(named, 0)["broken"], "a readable summary with an error is broken too")


func test_continue_row_is_the_newest_loadable() -> void:
	var rows: Array[Dictionary] = WorldListModel.rows([
		_entry("older", "Older", T1),
		{"slug": "broken", "error": "bad", "saved": T2 + 50},
		_entry("newer", "Newer", T2),
	] as Array[Dictionary], 0)
	assert_eq(rows[0]["slug"], "broken", "a broken save can still sort first")
	assert_eq(WorldListModel.continue_row(rows)["slug"], "newer", "Continue skips broken saves")
	assert_eq(WorldListModel.continue_row(WorldListModel.rows([{"slug": "b", "error": "bad"}] as Array[Dictionary], 0)),
			{}, "only broken saves: no Continue")
	assert_eq(WorldListModel.continue_row([] as Array[Dictionary]), {}, "no worlds: no Continue")
	assert_eq(MainMenu.continue_caption(rows[1]), "Newer, Day 1")
	assert_eq(MainMenu.continue_caption({}), "")


func test_play_time_text() -> void:
	assert_eq(WorldListModel.play_time_text(0), "0:00")
	assert_eq(WorldListModel.play_time_text(59 * ClockState.TICKS_PER_SECOND), "0:00", "minutes round down")
	assert_eq(WorldListModel.play_time_text(60 * ClockState.TICKS_PER_SECOND), "0:01")
	assert_eq(WorldListModel.play_time_text(125 * 60 * ClockState.TICKS_PER_SECOND), "2:05")
	assert_eq(WorldListModel.play_time_text(-5), "0:00")


func test_rows_from_a_real_store() -> void:
	var root: String = "user://_test_saves/list_%d" % Time.get_ticks_usec()
	var store: SaveStore = SaveStore.new(root)
	var info: SaveInfo = SaveInfo.new()
	info.world_name = "Stored"
	info.created_unix = T1
	info.saved_unix = T2
	var state: GameState = MapFixture.grass_state(8, 8, 1)
	MapFixture.add_player(state, Vector2(40, 40))
	assert_eq(store.write("stored", SaveFormat.encode(state, info)), "")
	DirAccess.make_dir_recursive_absolute(store.world_dir("junk"))
	var junk: FileAccess = FileAccess.open(store.world_dir("junk").path_join(SaveStore.SAVE_FILE), FileAccess.WRITE)
	junk.store_string("{not json")
	junk.close()
	var rows: Array[Dictionary] = WorldListModel.rows(store.list_worlds(), 0)
	assert_eq(_slugs(rows), ["stored", "junk"] as Array[String])
	assert_eq(rows[0]["name"], "Stored")
	assert_false(rows[0]["broken"])
	assert_true(rows[1]["broken"], "unreadable save listed as broken")
	assert_ne(rows[1]["error"], "", "with its error")
	store.delete_world("stored")
	store.delete_world("junk")
	DirAccess.remove_absolute(root)
	DirAccess.remove_absolute(root.get_base_dir())
