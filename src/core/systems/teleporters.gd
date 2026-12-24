class_name Teleporters
extends RefCounted
## Teleporters (SPEC 11.5): two of the same colour are linked, and stepping through one
## (InteractCommand) puts the player on the other. Pure unless a function says it changes
## state.
##
## The colour is KEY_LINK of the structure, 0..LINKS - 1. At most two share one: a new
## teleporter joins one that is still alone (first_link), and changing the colour with a
## hammer (next_link) skips the colours that have two already. With every colour taken it has
## NO_LINK and does nothing.
##
## The player arrives on the partner itself, or on the nearest free tile when someone stands
## there, at most ARRIVAL_TILES away; without one it does not go. After a jump the player
## waits the def's work_ticks (PlayerState.teleport_cooldown_ticks).

const LINKS: int = 8
const NO_LINK: int = -1
const ARRIVAL_TILES: float = 2.0


## Colour of the teleporter on `tile` (NO_LINK when it has none).
static func link_of(world: WorldState, tile: Vector2i) -> int:
	return world.structure_int(tile, WorldState.KEY_LINK, NO_LINK)


## The other teleporter of this one's colour, or Structures.NOWHERE.
static func partner_of(world: WorldState, tile: Vector2i) -> Vector2i:
	var link: int = link_of(world, tile)
	if link != NO_LINK:
		for other: Vector2i in world.working_structures(StructureDef.WORK_TELEPORTER):
			if other != tile and link_of(world, other) == link:
				return other
	return Structures.NOWHERE


## Colour for a teleporter about to be built: one with a single teleporter, else an unused
## one, else NO_LINK.
static func first_link(world: WorldState) -> int:
	var counts: Array[int] = _counts(world, Structures.NOWHERE)
	var alone: int = counts.find(1)
	return alone if alone >= 0 else counts.find(0)


## The next colour after its own that the teleporter on `tile` can have (its own when every
## other one is taken).
static func next_link(world: WorldState, tile: Vector2i) -> int:
	var link: int = link_of(world, tile)
	var counts: Array[int] = _counts(world, tile)
	for step: int in range(1, LINKS + 1):
		var candidate: int = posmod(link + step, LINKS)
		if counts[candidate] < 2:
			return candidate
	return link


## Where a player using the teleporter on `tile` arrives (feet position), or Vector2.INF
## when there is no partner or no room.
static func arrival(state: GameState, tile: Vector2i) -> Vector2:
	var partner: Vector2i = partner_of(state.world, tile)
	if partner == Structures.NOWHERE:
		return Vector2.INF
	var center: Vector2 = WorldMap.tile_to_world(partner)
	var spot: Vector2 = Presence.free_spot(state, center)
	var is_free: bool = not Collision.is_box_blocked(state, spot, Collision.PLAYER_BOX) \
			and not Collision.is_tile_under_body(state, WorldMap.world_to_tile(Interaction.feet_center(spot)))
	if not is_free or spot.distance_to(center) > ARRIVAL_TILES * WorldMap.TILE_SIZE:
		return Vector2.INF
	return spot


## "" when `player` can use the teleporter on `tile` now, else the reason.
static func check(state: GameState, player: PlayerState, tile: Vector2i) -> String:
	if partner_of(state.world, tile) == Structures.NOWHERE:
		return "needs a second teleporter of this colour"
	if player.teleport_cooldown_ticks > 0:
		return "teleporter is recharging"
	if arrival(state, tile) == Vector2.INF:
		return "no room on the other side"
	return ""


## Moves `player` through the teleporter on `tile`: `player_teleported` {from, position,
## tile, to_tile}. Call only when check() is "". Changes state.
static func use(state: GameState, player: PlayerState, tile: Vector2i) -> GameEvent:
	var from: Vector2 = player.position
	var partner: Vector2i = partner_of(state.world, tile)
	player.position = arrival(state, tile)
	player.is_sprinting = false
	Motion.stop(player)
	player.teleport_cooldown_ticks = state.world.structure_def_at(tile).work_ticks
	return GameEvent.new(&"player_teleported",
			{"from": from, "position": player.position, "tile": tile, "to_tile": partner}, player.id)


## Teleporters per colour, without the one on `except`.
static func _counts(world: WorldState, except: Vector2i) -> Array[int]:
	var counts: Array[int] = []
	counts.resize(LINKS)
	for tile: Vector2i in world.working_structures(StructureDef.WORK_TELEPORTER):
		var link: int = link_of(world, tile)
		if tile != except and link >= 0 and link < LINKS:
			counts[link] += 1
	return counts
