extends TestCase
## The co-op line of the HUD (task 27b): who came and went, for how long, the count of who
## is in bed and the hint for the one who waits there, and the small panel that shows it.

var _news: CoopNews


func before_each() -> void:
	_news = CoopNews.new()
	_news.local_id = 2


func _state(sleeping: Array[int], players: int = 3) -> GameState:
	var state: GameState = MapFixture.grass_state(20, 20, 3)
	for id: int in range(1, players + 1):
		var player: PlayerState = PlayerState.new()
		player.id = id
		player.name = "P%d" % id
		player.sleeping = sleeping.has(id)
		state.players[id] = player
	return state


func test_joined_and_left_but_not_the_own() -> void:
	_news.player_joined(2, "Me")
	assert_eq(_news.lines(), [] as Array[String], "the own coming is no news")
	_news.player_joined(3, "Ann")
	_news.advance(1.0)
	_news.player_left(1, "Ben")
	assert_eq(_news.lines(), ["Ann joined", "Ben left"] as Array[String], "oldest first")
	_news.advance(CoopNews.NEWS_SECONDS - 0.9)
	assert_eq(_news.lines(), ["Ben left"] as Array[String], "each for its own time")
	_news.advance(1.0)
	assert_eq(_news.lines(), [] as Array[String])


func test_the_oldest_goes_when_there_are_many() -> void:
	for i: int in 5:
		_news.player_joined(10 + i, "F%d" % i)
	assert_eq(_news.lines(), ["F2 joined", "F3 joined", "F4 joined"] as Array[String])


func test_bed_count_and_hint() -> void:
	assert_eq(CoopNews.sleep_line(_state([])), "", "nobody in bed")
	assert_eq(CoopNews.sleep_line(_state([1, 3])), "2/3 in bed")
	assert_eq(CoopNews.sleep_line(_state([1], 1)), "", "never in single player")
	assert_eq(CoopNews.sleep_line(null), "")
	assert_eq(CoopNews.hint(_state([1, 3]), 1), "Move to get up", "waiting in bed oneself")
	assert_eq(CoopNews.hint(_state([1, 3]), 2), "", "awake")
	assert_eq(CoopNews.hint(null, 1), "")


func test_the_panel_shows_only_what_there_is() -> void:
	var panel: CoopMessage = CoopMessage.new()
	panel.show_lines([], "", "")
	assert_false(panel.visible, "single player never sees it")
	panel.show_lines(["Ann joined"], "2/3 in bed", "Move to get up")
	assert_true(panel.visible)
	assert_eq(panel.lines(), ["Ann joined", "2/3 in bed", "Move to get up"] as Array[String])
	panel.show_lines(["WWWWWWWWWWWWWWWW joined"], "", "")
	assert_true(panel.get_combined_minimum_size().x <= CoopMessage.MAX_WIDTH + 20.0, "a wide name stays in its space")
	panel.show_lines(["[b]Ann[/b] joined"], "", "")
	assert_eq(panel.lines(), ["[b]Ann[/b] joined"] as Array[String], "names are plain text")
	panel.free()
