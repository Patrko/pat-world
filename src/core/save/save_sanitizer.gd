class_name SaveSanitizer
extends RefCounted
## Drops what a loaded save refers to but the content no longer defines (an item,
## structure, crop, enemy, NPC, quest, skill or recipe removed from data/), so a save
## from an older content set loads without crashing. Each dropped thing gives one
## `save_content_dropped` event {kind, id, where, count}; player-owned things carry the
## player's id. SaveFormat.from_dict() runs it on every load.

const EVENT: StringName = &"save_content_dropped"


## Removes every unknown reference from `state` (see the class comment) and returns the
## warning events, in a stable order. Changes state.
static func drop_unknown_content(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		_clean_player(state.players[player_id], events)
	var away_ids: Array[int] = []
	away_ids.assign(state.away_players.keys())
	away_ids.sort()
	for player_id: int in away_ids:
		_clean_player(state.away_players[player_id], events)
	_clean_world(state.world, events)
	_clean_entities(state, events)
	return events


static func _warn(events: Array[GameEvent], kind: String, id: StringName, where: String, count: int = 1,
		player_id: int = 0) -> void:
	events.append(GameEvent.new(EVENT, {"kind": kind, "id": String(id), "where": where, "count": count}, player_id))


## Empties the slots of `inventory` that hold unknown items.
static func _clean_inventory(inventory: Inventory, where: String, events: Array[GameEvent], player_id: int) -> void:
	for i: int in inventory.slot_count():
		var stack: ItemStack = inventory.get_slot(i)
		if stack != null and ContentDB.item(stack.item_id) == null:
			_warn(events, "item", stack.item_id, "%s slot %d" % [where, i], stack.count, player_id)
			inventory.set_slot(i, null)


static func _clean_player(player: PlayerState, events: Array[GameEvent]) -> void:
	var pid: int = player.id
	_clean_inventory(player.inventory, "player %d inventory" % pid, events, pid)
	for slot: StringName in player.equipment.keys():
		var item_id: StringName = player.equipment[slot]
		if ContentDB.item(item_id) == null:
			_warn(events, "item", item_id, "player %d equipment %s" % [pid, slot], 1, pid)
			player.equipment.erase(slot)
	for i: int in player.skill_slots.size():
		var skill_id: StringName = player.skill_slots[i]
		if not skill_id.is_empty() and ContentDB.skill(skill_id) == null:
			_warn(events, "skill", skill_id, "player %d skill slot %d" % [pid, i], 1, pid)
			player.skill_slots[i] = &""
	for skill_id: StringName in player.skill_cooldowns.keys():
		if ContentDB.skill(skill_id) == null:
			player.skill_cooldowns.erase(skill_id)
	for skill_id: StringName in player.skill_ticks.keys():
		if ContentDB.skill(skill_id) == null:
			player.skill_ticks.erase(skill_id)
			player.skill_targets.erase(skill_id)
	if not player.forced_skill.is_empty() and player.forced_skill != Motion.PULL and ContentDB.skill(player.forced_skill) == null:
		player.forced_skill = &""
	var quests: QuestState = player.quests
	for quest_id: StringName in quests.active.keys():
		if ContentDB.quest(quest_id) == null:
			_warn(events, "quest", quest_id, "player %d active quests" % pid, 1, pid)
			quests.active.erase(quest_id)
	for quest_id: StringName in quests.completed.keys():
		if ContentDB.quest(quest_id) == null:
			_warn(events, "quest", quest_id, "player %d completed quests" % pid, 1, pid)
			quests.completed.erase(quest_id)
	if not quests.tracked.is_empty() and not quests.active.has(quests.tracked):
		quests.tracked = &""
	for recipe_id: StringName in player.unlocked_recipes.keys():
		if ContentDB.recipe(recipe_id) == null:
			_warn(events, "recipe", recipe_id, "player %d unlocked recipes" % pid, 1, pid)
			player.unlocked_recipes.erase(recipe_id)
	for buff_id: StringName in player.buffs.keys():
		if ContentDB.buff(buff_id) == null:
			player.buffs.erase(buff_id)
	for npc_id: StringName in player.found_npcs.keys():
		if ContentDB.npc(npc_id) == null:
			player.found_npcs.erase(npc_id)
	for npc_id: StringName in player.bonds.keys():
		if ContentDB.npc(npc_id) == null:
			player.bonds.erase(npc_id)
			continue
		var bond: NpcBond = player.bonds[npc_id]
		if not bond.job_id.is_empty() and ContentDB.job(bond.job_id) == null:
			_warn(events, "job", bond.job_id, "player %d job" % pid, 1, pid)
			bond.job_id = &""


static func _clean_world(world: WorldState, events: Array[GameEvent]) -> void:
	for tile: Vector2i in world.structures.keys():
		var id: StringName = world.structure_id_at(tile)
		if ContentDB.structure(id) == null:
			_warn(events, "structure", id, "structure at %s" % SerialUtil.vec2i_key(tile))
			world.structures.erase(tile)
			continue
		var contents: Inventory = world.container_at(tile)
		if contents != null:
			_clean_inventory(contents, "chest at %s" % SerialUtil.vec2i_key(tile), events, 0)
	for tile: Vector2i in world.floors.keys():
		if ContentDB.structure(world.floors[tile]) == null:
			_warn(events, "structure", world.floors[tile], "floor at %s" % SerialUtil.vec2i_key(tile))
			world.floors.erase(tile)
	for tile: Vector2i in world.roofs.keys():
		if ContentDB.structure(world.roofs[tile]) == null:
			_warn(events, "structure", world.roofs[tile], "roof at %s" % SerialUtil.vec2i_key(tile))
			world.roofs.erase(tile)
	for tile: Vector2i in world.crops.keys():
		var crop_id: StringName = SerialUtil.to_string_name(world.crops[tile].get("crop_id"))
		if ContentDB.crop(crop_id) == null:
			# The tilled soil stays; it reverts on its own when left idle.
			_warn(events, "crop", crop_id, "crop at %s" % SerialUtil.vec2i_key(tile))
			world.crops.erase(tile)
	for tile: Vector2i in world.planted.keys():
		var node_id: StringName = world.node_id_at(tile)
		if ContentDB.node(node_id) == null:
			_warn(events, "node", node_id, "planted at %s" % SerialUtil.vec2i_key(tile))
			world.planted.erase(tile)
			world.node_state.erase(tile)


## Entities whose definition is unknown are removed; an NPC's bookkeeping goes with it.
static func _clean_entities(state: GameState, events: Array[GameEvent]) -> void:
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	for entity_id: int in ids:
		var e: EntityState = state.entities[entity_id]
		var known: bool = true
		var kind: String = "entity"
		match e.kind:
			EntityState.KIND_GROUND_ITEM, EntityState.KIND_PROJECTILE:
				known = ContentDB.item(e.def_id) != null
				kind = "item"
			EntityState.KIND_ENEMY:
				known = ContentDB.enemy(e.def_id) != null
				kind = "enemy"
			EntityState.KIND_ANIMAL:
				known = ContentDB.animal(e.def_id) != null
				kind = "animal"
			EntityState.KIND_NPC:
				known = ContentDB.npc(e.def_id) != null
				kind = "npc"
		if known:
			continue
		var count: int = GroundItems.count_of(e) if e.kind == EntityState.KIND_GROUND_ITEM else 1
		_warn(events, kind, e.def_id, "%s entity %d" % [e.kind, entity_id], count)
		state.entities.erase(entity_id)
	for npc_id: StringName in state.npcs.keys():
		if ContentDB.npc(npc_id) != null:
			if ContentDB.job(state.npcs[npc_id].job_id) == null:
				state.npcs[npc_id].job_id = &""
			continue
		var npc: NpcState = state.npcs[npc_id]
		if state.entities.has(npc.entity_id) and state.entities[npc.entity_id].kind == EntityState.KIND_NPC:
			state.entities.erase(npc.entity_id)
		_warn(events, "npc", npc_id, "npc state")
		state.npcs.erase(npc_id)
