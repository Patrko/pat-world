class_name Riding
extends RefCounted
## Riding a horse (SPEC 11.3). Static. PlayerState.mount is the entity id of the animal
## under the player, the animal's data "rider" the player's id; the animal is always where
## its rider is (sync(), after every movement).
##
## Mounted: SPEED_FACTOR times the walking speed (MoveCommand.speed_of), no sprinting, no
## stamina for it; hitting and gathering work, blocking and dodging do not. E gets off
## (DismountCommand). A hit of more than THROW_DAMAGE throws the rider off; fainting,
## sleeping and leaving the world end it too. The rider moves with its own small body, so
## it only ever stands on free ground; dismount() makes sure of it.

const SPEED_FACTOR: float = 1.8
const THROW_DAMAGE: int = 15


## The animal `player` rides, or null.
static func mount_of(state: GameState, player: PlayerState) -> EntityState:
	return Animals.by_id(state, player.mount) if player.mount != 0 else null


## "" when `player` can get on `animal` (its own, in reach: Animals.check), else the reason.
static func check(state: GameState, player: PlayerState, animal: EntityState) -> String:
	var def: AnimalDef = Animals.def_of(animal)
	if def == null or not def.rideable or Animals.is_baby(animal):
		return "that does not work"
	if not Animals.is_saddled(animal):
		return "needs a saddle"
	if Animals.rider_of(animal) != 0:
		return "somebody is riding it"
	if player.forced_ticks_left > 0 or player.sleeping:
		return "not now"
	if not EnemyAI.has_line_of_sight(state, Interaction.feet_center(player.position), Enemies.body_center(animal)):
		return "something is in the way"
	return ""


## Puts `player` on `animal`, which comes to the player: `mounted` {entity_id}. The shield
## goes down. Changes state.
static func mount(state: GameState, player: PlayerState, animal: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	player.mount = animal.id
	player.is_sprinting = false
	animal.data[Animals.KEY_RIDER] = float(player.id)
	Motion.start_entity(animal, Vector2.ZERO, 0)
	if player.blocking:
		player.blocking = false
		events.append(GameEvent.new(&"block_changed", {"active": false}, player.id))
	_follow(state, player, animal)
	events.append(GameEvent.new(&"mounted", {"entity_id": animal.id}, player.id))
	return events


## Gets `player` off, onto free ground; the animal stays there (its new home).
## `dismounted` {entity_id, reason: "off" / "thrown" / "fainted" / "sleep" / "left"}; when
## the player had to be moved, `position_corrected` first. Changes state.
static func dismount(state: GameState, player: PlayerState, reason: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player.mount == 0:
		return events
	var animal: EntityState = mount_of(state, player)
	var animal_id: int = player.mount
	player.mount = 0
	if animal != null:
		_follow(state, player, animal)
		animal.data[Animals.KEY_RIDER] = 0.0
		animal.velocity = Vector2.ZERO
		animal.ai_state = AnimalSystem.STATE_IDLE
		Animals.set_home(animal, animal.position)
	if Collision.is_box_blocked(state, player.position, Collision.PLAYER_BOX):
		player.position = Presence.free_spot(state, player.position)
		events.append(GameEvent.new(&"position_corrected", {"position": player.position}, player.id))
	events.append(GameEvent.new(&"dismounted", {"entity_id": animal_id, "reason": reason}, player.id))
	return events


## Moves every ridden animal to its rider and ends rides that cannot go on (AnimalSystem,
## every tick after the movement). Changes state.
static func sync(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.mount == 0:
			continue
		var animal: EntityState = mount_of(state, player)
		if animal == null:
			player.mount = 0
		elif player.fainted or player.hp <= 0:
			events.append_array(dismount(state, player, "fainted"))
		elif player.sleeping:
			events.append_array(dismount(state, player, "sleep"))
		else:
			_follow(state, player, animal)
	return events


static func _follow(_state: GameState, player: PlayerState, animal: EntityState) -> void:
	animal.velocity = player.position - animal.position
	animal.position = player.position
	animal.facing = player.facing
	animal.ai_state = AnimalSystem.STATE_WANDER if animal.velocity.length_squared() > 0.0001 else AnimalSystem.STATE_IDLE
