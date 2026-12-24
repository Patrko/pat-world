class_name HeldItemActions
extends RefCounted
## Which command the "use" action sends for the item in the selected hotbar slot and
## the target tile (usually Interaction.target()["tile"]). Static and pure: builds a
## command, never changes state. The command is not validated here; the server
## validates it and a rejection reason tells the player why nothing happened.
##
## Rules, first that applies:
## 1. a mature crop on the tile -> HarvestCommand (whatever is held);
## 2. a usable held item (food, bandage, potion: ItemDef.is_usable()) -> UseItemCommand
##    for the selected slot (eating works whatever the player faces);
## 3. a resource node that is not depleted on the tile -> GatherCommand;
## 4. by held item: hoe -> TillCommand, seed of a known crop -> PlantCommand, watering
##    can -> WaterCommand, placeable item (ItemDef.placeable) -> PlaceStructureCommand,
##    hammer on a damaged structure while its repair material is there ->
##    RepairStructureCommand, on any other tile with something built ->
##    RemoveStructureCommand; hoe on sand -> DigSandCommand;
## 5. otherwise AttackCommand(aim): a held weapon or tool with weapon stats swings, a
##    bow fires, anything else (or nothing) swings the equipped weapon or the fists
##    (Combat.weapon_of).
## Only an unknown player gives null.
##
## interact_for() is the interact key (E), whatever is held: an NPC on the tile ->
## TalkCommand; a structure with an interaction (door, chest, bed) -> InteractCommand; a
## mature crop -> HarvestCommand; a live resource node -> GatherCommand; the door of a
## house whose NPC is inside -> KnockCommand; else the
## nearest NPC within Npcs.TALK_REACH_PX -> TalkCommand; else null.


## The command for player `player_id` using its held item on `tile`, or null.
## `aim` is the attack direction (toward the mouse; zero = the facing).
static func command_for(state: GameState, player_id: int, tile: Vector2i, aim: Vector2 = Vector2.ZERO) -> Command:
	if not state.players.has(player_id):
		return null
	var player: PlayerState = state.players[player_id]
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	var def: ItemDef = null if stack == null else ContentDB.item(stack.item_id)
	var cmd: Command = null
	if Farming.is_mature(state, tile):
		cmd = HarvestCommand.new(tile)
	elif def != null and def.is_usable():
		cmd = UseItemCommand.new(player.hotbar_index)
	elif not state.world.live_node_at(tile).is_empty():
		cmd = GatherCommand.new(tile)
	elif def != null:
		cmd = _for_held_item(state, player, stack, def, tile)
	if cmd == null:
		cmd = AttackCommand.new(aim)
	if cmd != null:
		cmd.player_id = player_id
	return cmd


## The command for player `player_id` pressing the interact key on `tile`, or null.
static func interact_for(state: GameState, player_id: int, tile: Vector2i) -> Command:
	if not state.players.has(player_id):
		return null
	var cmd: Command = null
	var structure: StructureDef = state.world.structure_def_at(tile)
	var npc: EntityState = Npcs.at_tile(state, tile)
	if npc != null:
		cmd = TalkCommand.new(npc.id)
	elif structure != null and structure.interact != StructureDef.INTERACT_NONE:
		cmd = InteractCommand.new(tile)
	elif Farming.is_mature(state, tile):
		cmd = HarvestCommand.new(tile)
	elif not state.world.live_node_at(tile).is_empty():
		cmd = GatherCommand.new(tile)
	elif not NpcLife.inside_at(state, tile).is_empty():
		cmd = KnockCommand.new(tile)
	else:
		var nearest: EntityState = Npcs.nearest_in_reach(state, state.players[player_id])
		if nearest != null:
			cmd = TalkCommand.new(nearest.id)
	if cmd != null:
		cmd.player_id = player_id
	return cmd


## Step 4: the command for a tool-like held item on a tile with no mature crop and no
## live node, or null (step 5: attack).
static func _for_held_item(state: GameState, player: PlayerState, stack: ItemStack, def: ItemDef,
		tile: Vector2i) -> Command:
	if def.tool_kind == &"hoe":
		return DigSandCommand.new(tile) if DigSandCommand.can_dig(state, tile) else TillCommand.new(tile)
	if Farming.is_can(stack):
		return WaterCommand.new(tile)
	if ContentDB.crop_for_seed(stack.item_id) != null:
		return PlantCommand.new(tile)
	if not def.placeable.is_empty():
		return PlaceStructureCommand.new(tile)
	if def.tool_kind == Building.REMOVE_TOOL_KIND and state.world.has_anything_built(tile):
		if Structures.is_damaged(state.world, tile) \
				and player.inventory.has(state.world.structure_def_at(tile).repair_item):
			return RepairStructureCommand.new(tile)
		return RemoveStructureCommand.new(tile)
	return null
