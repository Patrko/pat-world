extends TestCase
## The look of the players of a co-op world (task 27b): who wears which tunic, the art for
## it, name labels that would overlap, and the friends on the map.


func _colors(ids: Array[int]) -> Array[int]:
	var found: Dictionary[int, int] = PlayerLook.color_indices(ids)
	var sorted: Array[int] = ids.duplicate()
	sorted.sort()
	var out: Array[int] = []
	for id: int in sorted:
		out.append(found[id])
	return out


func test_colour_rule() -> void:
	assert_eq(_colors([1]), [0] as Array[int], "single player: blue")
	assert_eq(_colors([1, 2, 3, 4]), [0, 1, 2, 3] as Array[int])
	assert_eq(_colors([1, 5]), [0, 1] as Array[int], "5 would be blue: the next free one")
	assert_eq(_colors([1, 2, 5, 6]), [0, 1, 2, 3] as Array[int], "5 and 6 move on, past what 5 took")
	assert_eq(_colors([1, 4, 8]), [0, 3, 1] as Array[int], "8 would be purple: wraps to red, blue is taken")
	assert_eq(_colors([1, 7]), [0, 2] as Array[int], "7 is green while nobody else is")


func test_colours_are_the_same_whatever_the_order_and_never_double() -> void:
	for ids: Array in [[1, 2, 3, 4], [1, 5, 9, 13], [1, 3, 7, 11], [1, 6, 10, 12], [1, 8, 9, 40]]:
		var typed: Array[int] = []
		typed.assign(ids)
		var want: Dictionary[int, int] = PlayerLook.color_indices(typed)
		typed.reverse()
		var got: Dictionary[int, int] = PlayerLook.color_indices(typed)
		var seen: Array[int] = []
		for id: int in typed:
			assert_eq(got[id], want[id], "player %d of %s" % [id, ids])
			assert_false(seen.has(got[id]), "colour %d twice in %s" % [got[id], ids])
			seen.append(got[id])
	assert_eq(PlayerLook.color_indices([1, 2, 3, 4, 5]).size(), 5, "more players than colours: no hang")


func test_colour_index_of_a_state() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 3)
	MapFixture.add_player(state, Vector2(168, 168))
	assert_eq(PlayerLook.color_index(state, 1), 0)
	assert_eq(PlayerLook.color_index(state, 9), 0, "not there")
	assert_eq(PlayerLook.color_index(null, 1), 0)


## The other tunics are the player sheet with other colours: same size, same frames, and
## exactly the same outline.
func test_every_tunic_has_a_sheet_like_the_players() -> void:
	var base: Image = (load("res://assets/placeholder/chars/player.png") as Texture2D).get_image()
	var layout: String = FileAccess.get_file_as_string("res://assets/placeholder/chars/player.json")
	for index: int in range(1, PlayerLook.COLOR_COUNT):
		var sheet: StringName = PlayerLook.sheet(index)
		var other: Image = (load("res://assets/placeholder/chars/%s.png" % sheet) as Texture2D).get_image()
		assert_eq(other.get_size(), base.get_size(), str(sheet))
		var changed: int = 0
		var shape_same: bool = true
		for y: int in base.get_height():
			for x: int in base.get_width():
				var a: Color = base.get_pixel(x, y)
				var b: Color = other.get_pixel(x, y)
				shape_same = shape_same and a.a == b.a
				changed += 1 if a != b else 0
		assert_true(shape_same, "%s: same silhouette" % sheet)
		assert_true(changed > 0, "%s: another colour" % sheet)
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/placeholder/chars/%s.json" % sheet))
		var base_info: Dictionary = JSON.parse_string(layout)
		for key: String in base_info:
			if base_info[key] is Dictionary or base_info[key] is float:
				assert_eq(str(info.get(key)), str(base_info[key]), "%s: %s" % [sheet, key])
	for index: int in PlayerLook.COLOR_COUNT:
		assert_not_null(UiAssets.map_marker(PlayerLook.marker(index)), "marker %d" % index)


func test_overlapping_labels_are_lifted() -> void:
	var a: Rect2i = Rect2i(100, 50, 30, 11)
	assert_eq(RemotePlayersView.label_lifts([a, Rect2i(200, 50, 30, 11)]), [0, 0] as Array[int], "apart: both stay")
	var lifts: Array[int] = RemotePlayersView.label_lifts([a, Rect2i(110, 48, 30, 11), Rect2i(90, 46, 30, 11)])
	assert_eq(lifts[0], 0, "the lowest one stays")
	var second: Rect2i = Rect2i(110, 48 - lifts[1], 30, 11)
	var third: Rect2i = Rect2i(90, 46 - lifts[2], 30, 11)
	assert_false(a.intersects(second) or a.intersects(third) or second.intersects(third), "no two on top of each other")
	assert_true(lifts[1] > 0 and lifts[2] > lifts[1] and lifts[2] < 30, "as low as they can be: %s" % str(lifts))
	assert_eq(RemotePlayersView.label_lifts([]), [] as Array[int])


func _friend(state: GameState, id: int, player_name: String, at: Vector2) -> void:
	var player: PlayerState = PlayerState.new()
	player.id = id
	player.name = player_name
	player.position = at
	state.players[id] = player


func test_friends_on_the_map() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 3)
	MapFixture.add_player(state, Vector2(168, 168))
	_friend(state, 5, "Ann", Vector2(40, 40))
	_friend(state, 2, "Ann", Vector2(72, 40))
	var friends: Array[Dictionary] = []
	for m: Dictionary in MapModel.markers(state, 1):
		if m["kind"] == MapModel.KIND_FRIEND:
			friends.append(m)
	if not assert_eq(friends.size(), 2, "both, not the own player"):
		return
	assert_eq(friends[0]["key"], PlayerLook.marker(1), "player 2 is red")
	assert_eq(friends[1]["key"], PlayerLook.marker(2), "player 5 is green: blue and red are taken")
	assert_eq(friends[0]["tile"], Vector2i(4, 2))
	var rows: Array[String] = []
	for row: Dictionary in MapModel.legend(MapModel.markers(state, 1)):
		rows.append(row["label"])
	assert_eq(rows.slice(0, 3), ["You", "Ann", "Ann"] as Array[String], "one line each, also with the same name")
	var seen_by_5: Array[Dictionary] = MapModel.markers(state, 5)
	assert_eq(seen_by_5[-1]["kind"], MapModel.KIND_PLAYER, "on their own screen player 5 is the arrow")
	assert_eq(seen_by_5[-1]["tile"], Vector2i(2, 2))
