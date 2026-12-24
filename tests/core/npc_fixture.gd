class_name NpcFixture
extends RefCounted
## A 48 x 48 grass world with the three dwellings, a lair, the NPCs at their doors
## (Npcs.create_all) and player 1 standing one tile south of the Hermit (in talk reach).
## `north` adds what version 2 maps have more: the Ranger's cabin and the ice cave.
## `south` adds the homes of the Alchemist and the Fisher and the dragon's nest.
## Enemy spawning is off. For NPC, dialogue, quest, trade and trader tests.

const HERMIT_RECT: Rect2i = Rect2i(10, 6, 3, 3) # door tile (11, 9)
const SMITH_RECT: Rect2i = Rect2i(30, 6, 3, 3) # door tile (31, 9)
const FARMER_RECT: Rect2i = Rect2i(10, 30, 3, 3) # door tile (11, 33)
const LAIR_RECT: Rect2i = Rect2i(36, 36, 2, 2)
const RANGER_RECT: Rect2i = Rect2i(30, 20, 3, 3) # door tile (31, 23)
const ICE_CAVE_RECT: Rect2i = Rect2i(44, 3, 2, 2)
const ALCHEMIST_RECT: Rect2i = Rect2i(20, 38, 3, 3) # door tile (21, 41)
const FISHER_RECT: Rect2i = Rect2i(30, 30, 3, 3) # door tile (31, 33)
const DRAGON_NEST_RECT: Rect2i = Rect2i(44, 44, 2, 2)
const SPAWN_TILE: Vector2i = Vector2i(24, 24)
## The player's start tile: one south of the Hermit's door tile.
const PLAYER_TILE: Vector2i = Vector2i(11, 10)

var state: GameState
var sim: Simulation
var player: PlayerState


func _init(rng_seed: int = 1, north: bool = false, south: bool = false) -> void:
	state = MapFixture.grass_state(48, 48, rng_seed)
	var map: WorldMap = state.world.map
	map.dwellings[&"hermit"] = HERMIT_RECT
	map.dwellings[&"smith"] = SMITH_RECT
	map.dwellings[&"farmer"] = FARMER_RECT
	map.lairs[WorldGen.LAIR_TROLL] = LAIR_RECT
	if north:
		map.dwellings[WorldGen.NPC_RANGER] = RANGER_RECT
		map.lairs[WorldGen.LAIR_ICE_CAVE] = ICE_CAVE_RECT
	if south:
		map.dwellings[&"alchemist"] = ALCHEMIST_RECT
		map.dwellings[&"fisher"] = FISHER_RECT
		if WorldGen.LAIR_IDS.has(QuestDef.REACH_DRAGON_NEST):
			map.lairs[QuestDef.REACH_DRAGON_NEST] = DRAGON_NEST_RECT
		else: # Until world generation knows this lair.
			map.dwellings[QuestDef.REACH_DRAGON_NEST] = DRAGON_NEST_RECT
	map.spawn_tile = SPAWN_TILE
	player = MapFixture.add_player(state, feet(PLAYER_TILE), 1, feet(SPAWN_TILE))
	player.facing = Vector2i.UP
	Npcs.create_all(state)
	sim = Simulation.new(state)


## Feet position centred on `tile` (a player's or an NPC's box).
static func feet(tile: Vector2i) -> Vector2:
	return LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX)


func npc(npc_id: StringName) -> EntityState:
	return Npcs.entity_of(state, npc_id)


## Stops NPCs from wandering away (removes NpcSystem; found flags and dialogue range
## checks then only happen through commands).
func freeze_npcs() -> void:
	sim.remove_system(NpcSystem)


## Moves player 1 to the centre of `tile`.
func put_player(tile: Vector2i, facing: Vector2i = Vector2i.UP) -> void:
	player.position = feet(tile)
	player.facing = facing


func step(times: int = 1) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for i: int in times:
		events.append_array(sim.step())
	return events


## Submits `cmd` and steps once.
func run(cmd: Command) -> Array[GameEvent]:
	sim.submit(cmd)
	return sim.step()


## Rejection reason of the first `command_rejected` event, else "".
static func rejection(events: Array[GameEvent]) -> String:
	for e: GameEvent in events:
		if e.type == &"command_rejected":
			return str(e.data.get("reason", ""))
	return ""


## Events of `type`, in order.
static func of_type(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


## Talks to NPC `npc_id` (moving the player next to it first when `move` is true).
func talk(npc_id: StringName, move: bool = true) -> Array[GameEvent]:
	var entity: EntityState = npc(npc_id)
	if move:
		player.position = entity.position + Vector2(0.0, 16.0)
	return run(TalkCommand.new(entity.id))


## Index of the choice with text `text` in node `node_id` of NPC `npc_id`'s dialogue
## (-1 when none).
static func choice_index(npc_id: StringName, node_id: StringName, text: String) -> int:
	var dialogue: DialogueDef = ContentDB.dialogue(ContentDB.npc(npc_id).dialogue)
	var choices: Array[Dictionary] = DialogueDef.choices_of(dialogue.node(node_id))
	for i: int in choices.size():
		if DialogueDef.choice_text(choices[i]) == text:
			return i
	return -1


## Takes the choice with text `text` in the player's current dialogue node.
func choose(text: String) -> Array[GameEvent]:
	var entity: EntityState = Npcs.npc_entity(state, player.dialogue_npc)
	var npc_id: StringName = entity.def_id if entity != null else &""
	var index: int = choice_index(npc_id, player.dialogue_node, text) if entity != null else -1
	return run(DialogueChoiceCommand.new(player.dialogue_npc, player.dialogue_node, index))


## Texts of the choices offered in the player's current dialogue node.
func offered_texts() -> Array[String]:
	var out: Array[String] = []
	for choice: Dictionary in Dialogue.current(state, player.id).get("choices", []):
		out.append(str(choice["text"]))
	return out
