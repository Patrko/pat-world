class_name HeldItemActions
extends RefCounted
## Which command the "use" action sends for the item in the selected hotbar slot and
## the target tile (usually Interaction.target()["tile"]). Static and pure: builds a
## command, never changes state. The command is not validated here; the server
## validates it and a rejection reason tells the player why nothing happened.
##
## Rules, first that applies:
## 0. fishing -> FishCommand (pulls the line in);
##    with a weapon, a tool or nothing in hand and a foe in reach of it where the mouse aims
##    (aims_at_foe) -> AttackCommand: a tree or crop in front never takes a hit meant for a foe;
##    fishing rod with water in the aim of the mouse -> FishCommand, also next to a tree;
## 1. a mature crop on the tile -> HarvestCommand (whatever is held);
## 2. a usable held item (food, bandage, potion: ItemDef.is_usable()) -> UseItemCommand
##    for the selected slot (eating works whatever the player faces);
##    then a weapon that works at a distance without ammo (SpecialWeapons.is_far_item: bombs,
##    staffs, boomerang, hook) -> AttackCommand, also in front of a tree or rock;
## 3. a resource node that is not depleted on the tile -> GatherCommand;
##    with an axe in hand also a stump or a sapling (Stumps);
## 4. by held item: hoe -> TillCommand (DigCommand at the place of a treasure map),
##    sapling -> PlantSaplingCommand, fishing rod with water in the aim -> FishCommand,
##    seed of a known crop -> PlantCommand, watering
##    can -> WaterCommand, placeable item (ItemDef.placeable) -> PlaceStructureCommand,
##    hammer on a damaged structure while its repair material is there ->
##    RepairStructureCommand, on any other tile with something built ->
##    RemoveStructureCommand; hoe on sand -> DigSandCommand;
## 5. otherwise AttackCommand(aim): a held weapon or tool with weapon stats swings, a
##    bow fires, anything else (or nothing) swings the equipped weapon or the fists
##    (Combat.weapon_of).
## Only an unknown player gives null.
##
## interact_for() is the interact key (E), whatever is held; what it means is decided by
## Interaction.target_at(): an NPC on the tile -> TalkCommand; a structure with an
## interaction (door, chest, bed) -> InteractCommand; a mature crop -> HarvestCommand; an
## animal -> AnimalCommand, the door of a house whose NPC is inside -> KnockCommand, the
## ridden horse -> DismountCommand; a live resource node, a
## stump or a sapling -> GatherCommand; anything else: the nearest NPC within
## Npcs.TALK_REACH_PX -> TalkCommand, else null.


## A shot is meant for a foe this close to the line of the aim (the whole angle).
const SHOT_ARC_DEGREES: float = 24.0


## The command for player `player_id` using its held item on `tile`, or null.
## `aim` is the attack direction (toward the mouse; zero = the facing).
static func command_for(state: GameState, player_id: int, tile: Vector2i, aim: Vector2 = Vector2.ZERO) -> Command:
	if not state.players.has(player_id):
		return null
	var player: PlayerState = state.players[player_id]
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	var def: ItemDef = null if stack == null else ContentDB.item(stack.item_id)
	var cmd: Command = null
	if player.fishing:
		cmd = FishCommand.new(player.fishing_tile)
	elif aims_at_foe(state, player, def, aim):
		cmd = AttackCommand.new(aim)
	elif aim != Vector2.ZERO and def != null and def.tool_kind == Fishing.ROD_KIND \
			and state.world.map.in_bounds(Fishing.water_tile(state, player, aim)):
		cmd = FishCommand.new(Fishing.water_tile(state, player, aim))
	elif Farming.is_mature(state, tile):
		cmd = HarvestCommand.new(tile)
	elif def != null and def.is_usable():
		cmd = UseItemCommand.new(player.hotbar_index)
	elif SpecialWeapons.is_far_item(def):
		cmd = AttackCommand.new(aim)
	elif not state.world.live_node_at(tile).is_empty():
		cmd = GatherCommand.new(tile)
	elif def != null and def.tool_kind == Stumps.TOOL_KIND and Stumps.can_dig_out(state.world, tile):
		cmd = GatherCommand.new(tile)
	elif def != null and def.tool_kind == Fishing.ROD_KIND:
		var water: Vector2i = Fishing.water_tile(state, player, aim)
		if state.world.map.in_bounds(water):
			cmd = FishCommand.new(water)
	elif def != null and def.tool_kind == &"hoe" and Treasure.map_slot(player, tile) >= 0:
		cmd = DigCommand.new(tile)
	elif def != null:
		cmd = _for_held_item(state, player, stack, def, tile)
	if cmd == null:
		cmd = AttackCommand.new(aim)
	if cmd != null:
		cmd.player_id = player_id
	return cmd


## True when an attack of `player` (holding `held`) toward `aim` would reach an enemy or a wild
## animal. Without an aim, or with something in hand that is no weapon or tool: false. Pure.
static func aims_at_foe(state: GameState, player: PlayerState, held: ItemDef, aim: Vector2) -> bool:
	if aim == Vector2.ZERO or (held != null and not Combat.holds_weapon_or_tool(held)):
		return false
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	var arc: float = SHOT_ARC_DEGREES if weapon.is_ranged() else weapon.arc_degrees
	var origin: Vector2 = Interaction.feet_center(player.position)
	for foe: EntityState in Enemies.living(state) + Animals.huntable(state):
		if Combat.sector_hits_circle(origin, aim, weapon.reach_px, arc, Enemies.body_center(foe), foe.radius):
			return true
	return false


## The command for player `player_id` pressing the interact key on `tile`, or null.
static func interact_for(state: GameState, player_id: int, tile: Vector2i) -> Command:
	if not state.players.has(player_id):
		return null
	var cmd: Command = null
	var player: PlayerState = state.players[player_id]
	var target: Dictionary = Interaction.target_at(state, player_id, tile)
	match target["kind"]:
		Interaction.KIND_NPC:
			cmd = TalkCommand.new(SerialUtil.to_int(target["entity_id"], 0))
		Interaction.KIND_NODE, Interaction.KIND_STUMP, Interaction.KIND_SAPLING:
			cmd = GatherCommand.new(tile)
		Interaction.KIND_ANIMAL:
			var action: StringName = target["action"]
			if action == Interaction.ACTION_DISMOUNT:
				cmd = DismountCommand.new()
			else:
				cmd = AnimalCommand.new(SerialUtil.to_int(target["entity_id"], 0), action)
		_:
			if not Interaction.comes_first(state, target):
				var nearest: EntityState = Npcs.nearest_in_reach(state, player)
				if nearest != null:
					cmd = TalkCommand.new(nearest.id)
			elif target["kind"] == Interaction.KIND_CROP:
				cmd = HarvestCommand.new(tile)
			elif target["kind"] == Interaction.KIND_DWELLING:
				cmd = KnockCommand.new(tile)
			else:
				var on: Vector2i = target["tile"]
				cmd = InteractCommand.new(on)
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
	if not def.plant_nodes.is_empty():
		return PlantSaplingCommand.new(tile)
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
