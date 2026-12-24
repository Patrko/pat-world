extends TestCase
## NPCs (task 18): dwelling block mask, NPCs at their doors, wandering, never hurt,
## found flags, talking and the dialogue range.

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()


func test_dwelling_block_mask() -> void:
	var map: WorldMap = f.state.world.map
	var rect: Rect2i = NpcFixture.HERMIT_RECT
	assert_eq(WorldMap.dwelling_solid_rect(rect), Rect2i(10, 7, 3, 2), "bottom 3x2 is solid")
	for x: int in range(rect.position.x, rect.end.x):
		var roof: Vector2i = Vector2i(x, rect.position.y)
		assert_true(map.is_footprint(roof), "roof row is still footprint")
		assert_false(map.is_solid_footprint(roof), "roof row is not solid")
		assert_true(map.is_walkable(roof), "roof row walkable")
		assert_false(Collision.is_tile_blocked(f.state, roof), "bodies walk under the roof")
		assert_false(ProjectileSystem.blocks_projectile(f.state, roof), "projectiles fly over the roof row")
		for y: int in range(rect.position.y + 1, rect.end.y):
			var solid: Vector2i = Vector2i(x, y)
			assert_false(map.is_walkable(solid), "solid %s" % solid)
			assert_true(Collision.is_tile_blocked(f.state, solid), "blocks bodies %s" % solid)
			assert_true(Collision.is_tile_blocked_flying(f.state, solid), "blocks flying %s" % solid)
			assert_true(ProjectileSystem.blocks_projectile(f.state, solid), "blocks projectiles %s" % solid)
	var mask: PackedByteArray = map.walkable_mask()
	assert_eq(mask[map.index_of(Vector2i(11, 6))], 1, "mask: roof row walkable")
	assert_eq(mask[map.index_of(Vector2i(11, 7))], 0, "mask: solid row blocks")
	assert_eq(mask[map.index_of(Vector2i(37, 37))], 0, "mask: the lair keeps its full footprint")
	# Nothing can be built under the roof.
	f.player.inventory.set_slot(0, ItemStack.new(&"wall", 5))
	f.put_player(Vector2i(11, 5), Vector2i.DOWN)
	assert_eq(Building.place_check(f.state, 1, Vector2i(11, 6)), "blocked", "no building on the roof row")
	assert_eq(Building.place_check(f.state, 1, Vector2i(11, 4)), "", "next to it is fine")
	# A body walks from the north into the roof row and stops at the solid part.
	var start: Vector2 = NpcFixture.feet(Vector2i(11, 4))
	var end: Vector2 = Collision.move_and_slide(f.state, start, Vector2(0, 40), Collision.PLAYER_BOX)
	assert_eq(end.y, 7.0 * 16.0, "stops flush with the solid rows")


func test_new_game_puts_npcs_at_their_doors() -> void:
	var sim: Simulation = Simulation.new_game(1)
	var state: GameState = sim.state
	for npc_id: StringName in [&"hermit", &"smith", &"farmer", &"ranger"]:
		var entity: EntityState = Npcs.entity_of(state, npc_id)
		if not assert_not_null(entity, "%s on the map" % npc_id):
			continue
		var door: Vector2i = WorldMap.entrance_tile(state.world.map.dwellings[npc_id])
		assert_eq(entity.kind, EntityState.KIND_NPC)
		assert_eq(WorldMap.world_to_tile(Interaction.feet_center(entity.position)), door, "%s at its door" % npc_id)
		assert_eq(state.npcs[npc_id].home_tile, door, "home tile")
		assert_false(Collision.is_box_blocked(state, entity.position, Collision.PLAYER_BOX), "%s stands free" % npc_id)
	assert_null(Npcs.entity_of(state, Npcs.TRADER), "the trader comes later")
	assert_eq(state.npcs[Npcs.TRADER].schedule_day, state.clock.day, "no visit on the first day")


func test_wandering_stays_near_home_and_is_deterministic() -> void:
	f.put_player(Vector2i(44, 3)) # far away: nobody talks
	var hermit: EntityState = f.npc(&"hermit")
	var home: Vector2 = NpcFixture.feet(f.state.npcs[&"hermit"].home_tile)
	var radius_px: float = ContentDB.npc(&"hermit").life_radius_tiles * 16.0
	var speed: float = ContentDB.npc(&"hermit").wander_speed_px
	var seen: Dictionary = {}
	var worst: Vector2 = Vector2.ZERO
	var last: Vector2 = hermit.position
	var trace: Array = []
	for i: int in 4000:
		f.step()
		var d: Vector2 = (hermit.position - home).abs()
		worst = worst.max(d)
		assert_true(hermit.position.distance_to(last) <= speed + 0.001, "slow steps")
		last = hermit.position
		seen[hermit.position.round()] = true
		trace.append(hermit.position)
		if Collision.is_box_blocked(f.state, hermit.position, Collision.PLAYER_BOX):
			fail("NPC inside a blocked tile at %s" % hermit.position)
			break
	assert_true(worst.x <= radius_px + 0.001 and worst.y <= radius_px + 0.001, "within %s px of home: %s" % [radius_px, worst])
	assert_true(seen.size() > 20, "it wandered (%d spots)" % seen.size())
	var g: NpcFixture = NpcFixture.new()
	g.put_player(Vector2i(44, 3))
	for i: int in 4000:
		g.step()
	assert_eq(g.npc(&"hermit").position, trace[3999], "same seed, same walk")
	var h: NpcFixture = NpcFixture.new(2)
	h.put_player(Vector2i(44, 3))
	var other: Array = []
	for i: int in 4000:
		h.step()
		other.append(h.npc(&"hermit").position)
	assert_ne(other, trace, "another seed, another day")


func test_npc_stands_still_facing_the_talker() -> void:
	f.step(300)
	var hermit: EntityState = f.npc(&"hermit")
	f.player.position = hermit.position + Vector2(-14, 0)
	assert_eq(NpcFixture.rejection(f.run(TalkCommand.new(hermit.id))), "")
	var at: Vector2 = hermit.position
	f.step(200)
	assert_eq(hermit.position, at, "does not walk off mid-talk")
	assert_eq(hermit.facing, Vector2i.LEFT, "faces the player")


func test_npcs_are_never_damaged() -> void:
	f.freeze_npcs()
	var hermit: EntityState = f.npc(&"hermit")
	f.player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	var events: Array[GameEvent] = []
	for i: int in 5:
		events.append_array(f.run(AttackCommand.new(Vector2.UP)))
		f.step(20)
	assert_true(NpcFixture.of_type(events, &"attack_swung").size() > 0, "the swings happened")
	assert_true(NpcFixture.of_type(events, &"enemy_hit").is_empty(), "nothing hit")
	assert_eq(hermit.hp, 1, "unhurt")
	# Skills and a wolf next to it: enemies only ever go for players.
	var wolf: EntityState = Enemies.spawn(f.state, &"wolf", hermit.position + Vector2(20, 0))
	EnemyAI.init_ai(wolf, wolf.position, 0, f.state.rng.stream(&"test"), f.state.tick)
	f.put_player(Vector2i(44, 3)) # far from the wolf and from the lair (its troll)
	for i: int in 200:
		for e: GameEvent in f.step():
			if (e.type == &"enemy_windup" or e.type == &"enemy_attacked") and e.data["entity_id"] == wolf.id:
				fail("the wolf attacked with no player around")
	assert_eq(EnemyAI.target_of(wolf), 0, "no target")
	assert_true(f.state.entities.has(hermit.id), "still there")
	assert_eq(hermit.hp, 1)


func test_found_by_coming_near() -> void:
	var smith: EntityState = f.npc(&"smith")
	f.put_player(Vector2i(24, 9)) # 7 tiles from the smith's door
	var events: Array[GameEvent] = f.step()
	var found: Array[GameEvent] = NpcFixture.of_type(events, &"npc_found")
	assert_eq(found.size(), 0, "nothing within 6 tiles")
	assert_false(f.player.found_npcs.has(&"smith"))
	f.put_player(Vector2i(26, 9))
	found = NpcFixture.of_type(f.step(), &"npc_found")
	assert_eq(found.size(), 1, "found once")
	if found.size() == 1:
		assert_eq(found[0].data["npc_id"], &"smith")
		assert_eq(found[0].data["entity_id"], smith.id)
		assert_eq(found[0].data["home_tile"], Vector2i(31, 9))
		assert_eq(found[0].player_id, 1)
	assert_true(f.player.found_npcs.has(&"smith"))
	assert_true(NpcFixture.of_type(f.step(10), &"npc_found").is_empty(), "only the first time")


func test_found_by_talking() -> void:
	f.freeze_npcs()
	var events: Array[GameEvent] = f.run(TalkCommand.new(f.npc(&"hermit").id))
	assert_eq(NpcFixture.of_type(events, &"npc_found").size(), 1)
	assert_true(f.player.found_npcs.has(&"hermit"))
	assert_eq(events.back().type, &"dialogue_opened")


func test_talk_rules() -> void:
	f.freeze_npcs()
	var hermit: EntityState = f.npc(&"hermit")
	var events: Array[GameEvent] = f.run(TalkCommand.new(hermit.id))
	var opened: Array[GameEvent] = NpcFixture.of_type(events, &"dialogue_opened")
	if assert_eq(opened.size(), 1):
		assert_eq(opened[0].data, {"npc": hermit.id, "npc_id": &"hermit", "node": &"greet"})
	assert_eq([f.player.dialogue_npc, f.player.dialogue_node], [hermit.id, &"greet"])
	assert_eq(NpcFixture.rejection(f.run(TalkCommand.new(999))), "no such npc")
	var wolf: EntityState = Enemies.spawn(f.state, &"wolf", f.player.position + Vector2(10, 0))
	assert_eq(NpcFixture.rejection(f.run(TalkCommand.new(wolf.id))), "no such npc", "enemies do not talk")
	f.put_player(Vector2i(11, 12)) # 3 tiles off
	assert_eq(NpcFixture.rejection(f.run(TalkCommand.new(hermit.id))), "out of reach")
	f.put_player(NpcFixture.PLAYER_TILE)
	f.player.fainted = true
	assert_eq(TalkCommand.new(hermit.id).validate(f.state), "player fainted")
	f.player.fainted = false
	var cmd: Command = Command.from_dict(TalkCommand.new(hermit.id).to_dict())
	assert_true(cmd is TalkCommand and (cmd as TalkCommand).npc_entity_id == hermit.id, "round trip")


func test_interact_key_talks() -> void:
	f.freeze_npcs()
	var hermit: EntityState = f.npc(&"hermit")
	var target: Dictionary = Interaction.target(f.state, 1)
	assert_eq([target["kind"], target["id"], target.get("entity_id")], [Interaction.KIND_NPC, &"hermit", hermit.id],
			"facing the hermit")
	var cmd: Command = HeldItemActions.interact_for(f.state, 1, target["tile"])
	assert_true(cmd is TalkCommand and (cmd as TalkCommand).npc_entity_id == hermit.id, "E on the NPC talks")
	# Facing away, nothing else there: the NPC in reach still answers.
	f.player.facing = Vector2i.DOWN
	cmd = HeldItemActions.interact_for(f.state, 1, Interaction.target(f.state, 1)["tile"])
	assert_true(cmd is TalkCommand, "nearest NPC in reach")
	f.put_player(Vector2i(20, 20))
	assert_null(HeldItemActions.interact_for(f.state, 1, Interaction.target(f.state, 1)["tile"]), "nobody near")


func test_dialogue_closes_when_walking_away_and_on_request() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	f.player.position = hermit.position + Vector2(0, 16)
	f.run(TalkCommand.new(hermit.id))
	f.player.position = hermit.position + Vector2(0, 40)
	assert_true(NpcFixture.of_type(f.step(), &"dialogue_closed").is_empty(), "40 px: still talking")
	f.player.position = hermit.position + Vector2(0, 60)
	var closed: Array[GameEvent] = NpcFixture.of_type(f.step(), &"dialogue_closed")
	assert_eq(closed.size(), 1, "walked away")
	assert_eq([f.player.dialogue_npc, f.player.dialogue_node], [0, &""])
	f.player.position = hermit.position + Vector2(0, 16)
	f.run(TalkCommand.new(hermit.id))
	closed = NpcFixture.of_type(f.run(CloseDialogueCommand.new()), &"dialogue_closed")
	assert_eq(closed.size(), 1, "closed by the player")
	if closed.size() == 1:
		assert_eq(closed[0].data, {"npc": hermit.id})
	assert_eq(NpcFixture.rejection(f.run(CloseDialogueCommand.new())), "not in a dialogue")
