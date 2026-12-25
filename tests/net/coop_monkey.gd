class_name CoopMonkey
extends RefCounted
## Made-up commands of every kind a client may send, for the co-op tests: mostly things that make sense
## somewhere near, sometimes nonsense. Static.


static func command(state: GameState, player: PlayerState, at: Vector2, rng: RandomNumberGenerator) -> Command:
	var slot: int = _int(rng, Inventory.SIZE)
	var other: int = _int(rng, Inventory.SIZE)
	var tile: Vector2i = WorldMap.world_to_tile(at) + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 3))
	var aim: Vector2 = Vector2.from_angle(rng.randf() * TAU)
	var db: ContentDB = ContentDB.get_default()
	var body: int = 0
	var bodies: Array = state.entities.keys()
	if not bodies.is_empty():
		body = bodies[rng.randi_range(0, bodies.size() - 1)]
	match CommandCodec.CLIENT_TYPES[rng.randi_range(0, CommandCodec.CLIENT_TYPES.size() - 1)]:
		&"select_hotbar": return SelectHotbarCommand.new(_int(rng, 8))
		&"gather": return GatherCommand.new(tile)
		&"use_item": return UseItemCommand.new(slot)
		&"move_item": return MoveItemCommand.new(slot, other)
		&"split_stack": return SplitStackCommand.new(slot, _int(rng, 6))
		&"drop_item": return DropItemCommand.new(slot, _int(rng, 4))
		&"craft": return CraftCommand.new(_id(db.recipes, rng), _int(rng, 3))
		&"till": return TillCommand.new(tile)
		&"plant": return PlantCommand.new(tile)
		&"water": return WaterCommand.new(tile)
		&"harvest": return HarvestCommand.new(tile)
		&"place_structure": return PlaceStructureCommand.new(tile)
		&"remove_structure": return RemoveStructureCommand.new(tile)
		&"interact": return InteractCommand.new(tile)
		&"container_move": return ContainerMoveCommand.new(tile, slot, ContainerMoveCommand.PLAYER, other, _int(rng, 9) - 1)
		&"attack": return AttackCommand.new(aim, _int(rng, 200))
		&"dodge": return DodgeCommand.new(aim)
		&"set_block": return SetBlockCommand.new(rng.randf() < 0.5)
		&"use_skill": return UseSkillCommand.new(_int(rng, 2), aim, _int(rng, 200))
		&"assign_skill": return AssignSkillCommand.new(_int(rng, 2), _id(db.skills, rng))
		&"spend_stat_point": return SpendStatPointCommand.new(PlayerState.STAT_KEYS[rng.randi_range(0, 3)])
		&"equip": return EquipCommand.new(slot)
		&"unequip": return UnequipCommand.new([&"weapon", &"shield", &"armor"][rng.randi_range(0, 2)])
		&"talk": return TalkCommand.new(body)
		&"dialogue_choice": return DialogueChoiceCommand.new(player.dialogue_npc, player.dialogue_node, _int(rng, 4))
		&"close_dialogue": return CloseDialogueCommand.new()
		&"track_quest": return TrackQuestCommand.new(_id(db.quests, rng))
		&"trade": return TradeCommand.new(body, _int(rng, 6), _int(rng, 5), rng.randf() < 0.5)
		&"build": return BuildCommand.new(_id(db.structures, rng), tile)
		&"repair_structure": return RepairStructureCommand.new(tile)
		&"dig_sand": return DigSandCommand.new(tile)
		&"close_shop": return CloseShopCommand.new()
		&"give_gift": return GiveGiftCommand.new(body, slot)
		&"knock": return KnockCommand.new(tile)
		&"animal": return AnimalCommand.new(body, Animals.ACTIONS[rng.randi_range(0, Animals.ACTIONS.size() - 1)])
		&"dismount": return DismountCommand.new()
		&"fish": return FishCommand.new(tile)
		&"dig": return DigCommand.new(tile)
		&"plant_sapling": return PlantSaplingCommand.new(tile)
		&"ping": return PingCommand.new(tile)
		&"drop_job": return DropJobCommand.new(ContentDB.npc_ids()[rng.randi_range(0, ContentDB.npc_ids().size() - 1)])
	return SetDifficultyCommand.new(&"normal")


## 0 to `below` - 1, now and then a number that makes no sense.
static func _int(rng: RandomNumberGenerator, below: int) -> int:
	if rng.randf() < 0.03:
		return [-1, 999999, -2147483647, 2147483647, below][rng.randi_range(0, 4)]
	return rng.randi_range(0, below - 1)


static func _id(defs: Dictionary, rng: RandomNumberGenerator) -> StringName:
	if rng.randf() < 0.03:
		return &"no_such_thing"
	var ids: Array = defs.keys()
	return ids[rng.randi_range(0, ids.size() - 1)]
