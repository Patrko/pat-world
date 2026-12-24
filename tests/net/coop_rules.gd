class_name CoopRules
extends RefCounted
## What has to be true in every co-op world at any time, for the co-op tests. Static.


## Everything that is wrong in `state`.
static func broken(state: GameState) -> Array[String]:
	var out: Array[String] = []
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if not player.position.is_finite() or player.hp < 0 or player.hp > player.max_hp or player.stamina < 0.0 \
				or player.stamina > player.max_stamina or player.hunger < 0.0:
			out.append("player %d is broken: %s hp %d stamina %f" % [player_id, player.position, player.hp, player.stamina])
		if player.mount != 0:
			var horse: EntityState = Animals.by_id(state, player.mount)
			if horse == null or Animals.rider_of(horse) != player_id or horse.position != player.position:
				out.append("player %d rides animal %d, which does not carry it" % [player_id, player.mount])
		if player.forced_ticks_left <= 0 and Collision.is_box_blocked(state, player.position, Collision.PLAYER_BOX):
			out.append("player %d stands in something at %s" % [player_id, player.position / 16.0])
		_check_bag(player.inventory, "player %d" % player_id, out)
	for player_id: int in state.away_players:
		var player: PlayerState = state.away_players[player_id]
		if player.mount != 0 or player.fishing or player.sleeping or player.dialogue_npc != 0 or player.trading_npc != 0 or player.fainted:
			out.append("player %d is away but busy" % player_id)
		if state.players.has(player_id):
			out.append("player %d is here and away" % player_id)
	var followers: Dictionary[int, int] = {}
	for entity_id: int in state.entities:
		var entity: EntityState = state.entities[entity_id]
		if not entity.position.is_finite() or not entity.velocity.is_finite():
			out.append("%s %d is nowhere" % [entity.def_id, entity_id])
		if entity.kind == EntityState.KIND_ANIMAL:
			var rider: int = Animals.rider_of(entity)
			if rider != 0 and (not state.players.has(rider) or state.players[rider].mount != entity_id):
				out.append("animal %d has rider %d, who does not ride it" % [entity_id, rider])
			if Animals.is_tamed(entity) and not Animals.is_staying(entity) and Animals.def_of(entity).companion:
				followers[Animals.owner_of(entity)] = followers.get(Animals.owner_of(entity), 0) + 1
	for owner: int in followers:
		if followers[owner] > 1:
			out.append("%d pets follow player %d" % [followers[owner], owner])
	for tile: Vector2i in state.world.structures:
		if state.world.container_at(tile) != null:
			_check_bag(state.world.container_at(tile), "container %s" % tile, out)
	return out


static func _check_bag(bag: Inventory, whose: String, out: Array[String]) -> void:
	for i: int in bag.slot_count():
		var stack: ItemStack = bag.get_slot(i)
		if stack != null and (stack.count < 1 or stack.count > Inventory.max_stack_of(stack.item_id)):
			out.append("%s has %d %s in slot %d" % [whose, stack.count, stack.item_id, i])


## What a player finds again when it comes back.
static func belongings(player: PlayerState) -> Dictionary:
	var bonds: Dictionary = {}
	for npc_id: StringName in player.bonds:
		bonds[npc_id] = str(player.bonds[npc_id].to_dict())
	return {"bag": str(player.inventory.to_dict()), "level": player.level, "xp": player.xp, "equipment": str(player.equipment),
			"skills": str(player.skill_slots), "hearts and jobs": str(bonds), "quests": str(player.quests.to_dict()),
			"recipes": str(player.unlocked_recipes.keys()), "fainted": player.fainted}


## What a player who leaves now would leave in the middle of.
static func doing(state: GameState, player: PlayerState) -> String:
	if player.mount != 0:
		return "riding"
	if player.fishing:
		return "fishing"
	if not player.skill_ticks.is_empty():
		return "a skill"
	if player.forced_ticks_left > 0:
		return "a dash"
	if player.dialogue_npc != 0:
		return "a talk"
	if player.sleeping:
		return "sleeping"
	if player.fainted:
		return "fainted"
	if not state.world.events.strikes.is_empty():
		return "a strike"
	if BloodMoon.is_active(state):
		return "a blood moon"
	return "nothing"


## What goes on around the player: "rain, a bomb in the air".
static func around(state: GameState, player: PlayerState) -> String:
	var out: PackedStringArray = PackedStringArray()
	if Weather.is_rainy(state):
		out.append("rain")
	if BloodMoon.is_active(state):
		out.append("a blood moon")
	for strike: Dictionary in state.world.events.strikes:
		out.append("a %s falling" % strike.get("kind", "strike"))
		break
	for entity: EntityState in state.entities.values():
		if entity.kind == EntityState.KIND_PROJECTILE and entity.data.has(ThrownWeapons.KEY_FUSE):
			out.append("a bomb in the air")
			break
	var dragon: EntityState = LairBoss.living_boss(state, &"dragon")
	if dragon != null and dragon.position.distance_to(player.position) < 320.0:
		out.append("the dragon")
	if Terrain.is_wastes(state.world.terrain_at(WorldMap.world_to_tile(player.position))):
		out.append("the Ember Wastes")
	if Pets.following(state, player.id) != null:
		out.append("with a pet")
	return ", ".join(out)
