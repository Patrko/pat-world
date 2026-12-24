class_name AnimalCommand
extends Command
## Does `action` (Animals.ACTIONS) with the animal `entity` (SPEC 11.3): the interact key.
## `entity` can also be a weak enemy that can be tamed (action feed). Rules and reasons in
## Animals.check. Emits what the action does (Animals, Pets, Riding); saddling
## `animal_saddled` {entity_id}, petting `animal_petted` {entity_id, def_id}, looking
## `animal_looked` {entity_id, def_id, food}.

const TYPE: StringName = &"animal"

var entity: int = 0
var action: StringName = &""


func _init(p_entity: int = 0, p_action: StringName = &"") -> void:
	entity = p_entity
	action = p_action


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	var target: EntityState = state.entities.get(entity, null)
	if target == null or (target.kind != EntityState.KIND_ANIMAL and target.kind != EntityState.KIND_ENEMY):
		return "no such animal"
	if not Animals.ACTIONS.has(action):
		return "unknown action"
	return Animals.check(state, player, target, action)


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var target: EntityState = state.entities[entity]
	match action:
		Animals.ACTION_FEED:
			player.inventory.take(player.hotbar_index, 1)
			events.append(GameEvent.new(&"inventory_changed", {}, player_id))
			if target.kind == EntityState.KIND_ENEMY:
				events.append_array(Pets.tame_enemy(state, player, target))
			else:
				events.append_array(Animals.feed(state, target, player_id))
		Animals.ACTION_COLLECT:
			events.append_array(Animals.collect(state, player, target))
		Animals.ACTION_SADDLE:
			player.inventory.take(player.hotbar_index, 1)
			target.data[Animals.KEY_SADDLED] = true
			events.append(GameEvent.new(&"animal_saddled", {"entity_id": entity}, player_id))
			events.append(GameEvent.new(&"inventory_changed", {}, player_id))
		Animals.ACTION_RIDE:
			events.append_array(Riding.mount(state, player, target))
		Animals.ACTION_STAY:
			events.append_array(Pets.set_following(state, target, false))
		Animals.ACTION_FOLLOW:
			events.append_array(Pets.set_following(state, target, true))
		Animals.ACTION_PET:
			events.append(GameEvent.new(&"animal_petted", {"entity_id": entity, "def_id": target.def_id}, player_id))
		Animals.ACTION_LOOK:
			events.append(GameEvent.new(&"animal_looked",
					{"entity_id": entity, "def_id": target.def_id, "food": Animals.def_of(target).food}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"entity": entity, "action": String(action)}


func _args_from_dict(args: Dictionary) -> void:
	entity = SerialUtil.to_int(args.get("entity"), 0)
	action = SerialUtil.to_string_name(args.get("action"))
