class_name Presence
extends RefCounted
## Players coming into and leaving a co-op world (SPEC 10.3), used by JoinCommand and
## LeaveCommand. Static; the functions marked pure never change the state.
##
## GameState.players holds only the players in the world now, so every rule that goes over
## the players ignores the ones who left. Their PlayerState waits in GameState.away_players
## (saved with the world) and moves back when they return. Player GameState.OWNER_ID (1) is
## the owner of the world: always there, never away.
##
## A new player gets a new character at the world spawn (spawn_point like player 1's) on
## the nearest free tile. A returning one stands where it left, or on the nearest free tile
## when something was built there.

const MAX_PLAYERS: int = 4
## Longest player name, in characters.
const NAME_MAX_LENGTH: int = 16
## Rings of tiles searched for a free one.
const SEARCH_RINGS: int = 12


## A player name as it is kept and shown: characters that do not print (control
## characters, line breaks, zero-width and text-direction characters) removed, then
## trimmed. Pure.
static func clean_name(text: String) -> String:
	var out: String = ""
	for i: int in text.length():
		if _prints(text.unicode_at(i)):
			out += text[i]
	return out.strip_edges()


## True when `p_name` is a valid cleaned name. Pure.
static func is_valid_name(p_name: String) -> bool:
	return not p_name.is_empty() and p_name.length() <= NAME_MAX_LENGTH and clean_name(p_name) == p_name


static func _prints(c: int) -> bool:
	if c < 0x20 or (c >= 0x7f and c <= 0xa0) or c == 0xad:
		return false
	if (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202f) or (c >= 0x2060 and c <= 0x206f):
		return false
	if (c >= 0xd800 and c <= 0xf8ff) or c == 0xfeff or (c >= 0xfff0 and c <= 0xffff):
		return false
	return c <= 0x1ffff or (c >= 0x20000 and c <= 0x323af)


## The id for the next new player: one above every id this world has seen. Pure.
static func next_player_id(state: GameState) -> int:
	var highest: int = GameState.OWNER_ID
	for player_id: int in state.players:
		highest = maxi(highest, player_id)
	for player_id: int in state.away_players:
		highest = maxi(highest, player_id)
	return highest + 1


## Puts player `player_id` into the world under `p_name`: its waiting character, or a new
## one. Returns `player_joined` {name, returning, position} for it. Changes state.
static func enter(state: GameState, player_id: int, p_name: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.away_players.get(player_id, null)
	var returning: bool = player != null
	if returning:
		state.away_players.erase(player_id)
		if Collision.is_box_blocked(state, player.position, Collision.PLAYER_BOX):
			player.position = free_spot(state, player.position)
	else:
		player = PlayerState.new(player_id)
		player.spawn_point = WorldMap.tile_to_world(state.world.map.spawn_tile)
		player.position = free_spot(state, player.spawn_point)
	player.name = p_name
	state.players[player_id] = player
	events.append(GameEvent.new(&"player_joined", {"name": p_name, "returning": returning,
			"position": player.position}, player_id))
	if Sleep.sleeping_count(state) > 0:
		events.append(Sleep.changed_event(state))
	return events


## Takes player `player_id` out of the world: its dialogue and shop close, the shield drops, a
## forced motion and its skills stop, it gets out of bed, and a fainted player respawns first (with the
## usual losses, so leaving does not save the items). The rest of the character waits in
## away_players. Returns the events, last `player_left` {name}. Changes state.
static func leave(state: GameState, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players.get(player_id, null)
	if player == null:
		return events
	if player.dialogue_npc != 0:
		events.append(Npcs.close_dialogue(player))
	if player.trading_npc != 0:
		events.append(Trading.close(player))
	if player.fainted or player.hp <= 0:
		events.append(SurvivalSystem.respawn(state, player))
	Motion.stop(player)
	events.append_array(Riding.dismount(state, player, "left"))
	events.append_array(Fishing.stop(player, "stopped"))
	events.append_array(SkillSystem.stop_all(player))
	var pet: EntityState = Pets.following(state, player_id)
	if pet != null:
		# It waits here until its owner is back.
		Animals.set_home(pet, pet.position)
	player.blocking = false
	player.is_sprinting = false
	var others_sleep: bool = Sleep.sleeping_count(state) > 0
	player.sleeping = false
	state.players.erase(player_id)
	state.away_players[player_id] = player
	events.append(GameEvent.new(&"player_left", {"name": player.name}, player_id))
	if others_sleep:
		events.append(Sleep.changed_event(state))
	return events


## After loading a save that was written while friends were in the world: they are away
## now, and the owner is there. Changes state.
static func send_friends_away(state: GameState) -> void:
	for player_id: int in state.players.keys():
		if player_id != GameState.OWNER_ID:
			leave(state, player_id)
	if state.players.has(GameState.OWNER_ID):
		state.players[GameState.OWNER_ID].sleeping = false


## The feet position for a player on the free tile nearest to `around` (rings of tiles,
## each row by row): in the map, room for the player's box, nobody on it. `around` itself
## when there is none within SEARCH_RINGS. Pure.
static func free_spot(state: GameState, around: Vector2) -> Vector2:
	var center: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(around))
	for ring: int in SEARCH_RINGS + 1:
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var tile: Vector2i = center + Vector2i(dx, dy)
				var pos: Vector2 = WorldMap.tile_to_world(tile)
				if state.world.map.in_bounds(tile) and not Collision.is_box_blocked(state, pos, Collision.PLAYER_BOX) \
						and not Collision.is_tile_under_body(state, tile):
					return pos
	return around
