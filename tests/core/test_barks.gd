extends TestCase
## Remarks and waves of NPCs for a player who comes near (SPEC 11.8).

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.put_player(Vector2i(24, 24))


## Moves the player next to the Hermit and returns the events of one step.
func _come() -> Array[GameEvent]:
	f.player.position = f.npc(&"hermit").position + Vector2(0, 32)
	return f.step()


func _leave(ticks: int) -> void:
	f.put_player(Vector2i(24, 24))
	f.step(ticks)


func test_a_remark_when_coming_near() -> void:
	assert_true(NpcFixture.of_type(f.step(10), &"npc_bark").is_empty(), "far away")
	var barks: Array[GameEvent] = NpcFixture.of_type(_come(), &"npc_bark")
	if not assert_eq(barks.size(), 1):
		return
	assert_eq([barks[0].player_id, barks[0].data["npc"], barks[0].data["npc_id"]], [1, f.npc(&"hermit").id, &"hermit"])
	assert_ne(Barks.text_of(&"hermit", barks[0].data["bark_id"]), "")
	assert_true(NpcFixture.of_type(f.step(700), &"npc_bark").is_empty(), "standing there is not coming near")


func test_not_more_than_one_in_30_seconds() -> void:
	_come()
	_leave(100)
	assert_true(NpcFixture.of_type(_come(), &"npc_bark").is_empty(), "too soon")
	_leave(Barks.COOLDOWN_TICKS)
	assert_eq(NpcFixture.of_type(_come(), &"npc_bark").size(), 1)


func test_no_repeats_and_conditions_hold() -> void:
	f.freeze_npcs()
	f.player.hp = 10
	var bond: NpcBond = Friendship.bond_of(f.player, &"hermit")
	var said: Array[StringName] = []
	var conditional: int = 0
	for i: int in 60:
		var bark_id: StringName = Barks.pick(f.state, f.player, bond, &"hermit")
		var line: Dictionary = ContentDB.bark(&"hermit").line(bark_id)
		assert_true(Dialogue.conditions_met(f.state, f.player, line), "%s fits" % bark_id)
		assert_false(said.slice(-3).has(bark_id), "%s again" % bark_id)
		conditional += 0 if DialogueDef.conditions_of(line).is_empty() else 1
		said.append(bark_id)
		bond.recent_barks = said.slice(-3)
	assert_true(said.has(&"hurt"), "speaks about the wounds")
	assert_false(said.has(&"visits"), "not a friend yet")
	assert_true(conditional > 15, "what fits the moment comes up often: %d of 60" % conditional)


func test_waves_at_who_it_knows() -> void:
	assert_true(NpcFixture.of_type(_come(), &"npc_emote").is_empty(), "a stranger")
	f.talk(&"hermit")
	f.run(CloseDialogueCommand.new())
	_leave(100)
	var events: Array[GameEvent] = _come()
	var emotes: Array[GameEvent] = NpcFixture.of_type(events, &"npc_emote")
	if assert_eq(emotes.size(), 1):
		assert_eq([emotes[0].player_id, emotes[0].data["emote"]], [1, &"wave"])
	var at: Vector2 = f.npc(&"hermit").position
	f.step(20)
	assert_eq([f.npc(&"hermit").position, f.npc(&"hermit").facing], [at, Vector2i.DOWN], "stops and looks")


func test_silent_when_busy() -> void:
	f.player.position = f.npc(&"hermit").position + Vector2(0, 16)
	assert_true(NpcFixture.of_type(f.run(TalkCommand.new(f.npc(&"hermit").id)), &"npc_bark").is_empty(), "talking")
	f.step(5)
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position, 2)
	assert_true(NpcFixture.of_type(f.step(5), &"npc_bark").is_empty(), "busy with somebody else")
	assert_eq(friend.last_bark_tick, -1)
