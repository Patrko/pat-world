class_name DialogueModel
extends RefCounted
## Pure helpers behind the dialogue box (task 19a, SPEC 4.11). Static and node-free:
## built from Dialogue.current() (core rules: only the offered choices), never changes
## state. Results are plain Dictionaries, so the box can compare two with == and redraw
## only when something changed.
##
## view(): the open dialogue of a player: speaker name and sheet, the node text and the
## offered choices' texts with their {<place>_dir} tokens replaced (Dialogue.format(),
## directions measured from the talking NPC's dwelling; a visitor without one uses
## Dialogue.DIRECTIONS_FROM), numbered 1..N in offer order.
## Keys: number key k (0-based hotbar action index) picks the k-th offered choice;
## choice_for_key() maps it back to the choice's index in the node, which is what
## DialogueChoiceCommand carries.
## After the choices comes "Give a gift" (GiftModel.offer()) with the next number, and the
## view has what the portrait and the hearts show (SPEC 11.8): the speaker's id, its face
## (PortraitMood) and the player's friendship points with the NPC.
## Typewriter: revealed_count() characters after `elapsed` seconds (CHARS_PER_SECOND).

const CHARS_PER_SECOND: float = 90.0
## Number keys that can pick a choice (the hotbar keys 1-8).
const MAX_KEYS: int = 8


## {npc (entity id), npc_id, node, speaker: String (display name), sheet: StringName
## (character sheet id of the speaker), text: String (formatted), choices: [{index:
## int (choice index in the node), number: int (1-based), text: String (formatted)}],
## speaker_id, mood (a Portraits face), points: int, gift: GiftModel.offer()};
## {} when the player talks to nobody.
static func view(state: GameState, player_id: int) -> Dictionary:
	var current: Dictionary = Dialogue.current(state, player_id)
	if current.is_empty():
		return {}
	var npc_def: NpcDef = ContentDB.npc(SerialUtil.to_string_name(current.get("npc_id")))
	var from: StringName = directions_from(npc_def)
	var speaker: NpcDef = ContentDB.npc(SerialUtil.to_string_name(current.get("speaker")))
	if speaker == null:
		speaker = npc_def
	var choices: Array = []
	var offered: Array = current.get("choices", [])
	for i: int in offered.size():
		var choice: Dictionary = offered[i]
		choices.append({
			"index": SerialUtil.to_int(choice.get("index"), 0),
			"number": i + 1,
			"text": Dialogue.format(state, str(choice.get("text", "")), from),
		})
	return {
		"npc": SerialUtil.to_int(current.get("npc"), 0),
		"npc_id": SerialUtil.to_string_name(current.get("npc_id")),
		"node": SerialUtil.to_string_name(current.get("node")),
		"speaker": speaker.display_name if speaker != null else "",
		"sheet": speaker.sheet if speaker != null else &"",
		"text": Dialogue.format(state, str(current.get("text", "")), from),
		"choices": choices,
		"speaker_id": speaker.id if speaker != null else &"",
		"mood": PortraitMood.mood_of(state.players[player_id], Npcs.npc_entity(state,
				SerialUtil.to_int(current.get("npc"), 0)), SerialUtil.to_string_name(current.get("node"))),
		"points": Friendship.points(state.players[player_id], SerialUtil.to_string_name(current.get("npc_id"))),
		"gift": GiftModel.offer(state, player_id),
	}


## Dwelling the {<place>_dir} directions of NPC `def`'s lines are measured from.
static func directions_from(def: NpcDef) -> StringName:
	if def == null or def.home_dwelling.is_empty():
		return Dialogue.DIRECTIONS_FROM
	return def.home_dwelling


## Choice index in the node picked by number key `key_index` (0 = key 1), or -1 when
## that key has no choice.
static func choice_for_key(dialogue_view: Dictionary, key_index: int) -> int:
	var choices: Array = dialogue_view.get("choices", [])
	if key_index < 0 or key_index >= mini(choices.size(), MAX_KEYS):
		return -1
	var choice: Dictionary = choices[key_index]
	return SerialUtil.to_int(choice.get("index"), -1)


## The DialogueChoiceCommand for number key `key_index` (null when it picks nothing).
static func choice_command(dialogue_view: Dictionary, key_index: int, player_id: int) -> DialogueChoiceCommand:
	var index: int = choice_for_key(dialogue_view, key_index)
	if index < 0:
		return null
	var cmd: DialogueChoiceCommand = DialogueChoiceCommand.new(SerialUtil.to_int(dialogue_view.get("npc"), 0),
			SerialUtil.to_string_name(dialogue_view.get("node")), index)
	cmd.player_id = player_id
	return cmd


## Number of the "Give a gift" row of `dialogue_view` (after the choices); 0 = no such row.
static func gift_number(dialogue_view: Dictionary) -> int:
	var gift: Dictionary = dialogue_view.get("gift", {})
	if not SerialUtil.to_bool(gift.get("shown"), false):
		return 0
	var choices: Array = dialogue_view.get("choices", [])
	return choices.size() + 1


## The "N." label in front of choice `number`.
static func number_text(number: int) -> String:
	return "%s." % (KeyNames.short(StringName("hotbar_%d" % number)) if number <= MAX_KEYS else str(number))


## Characters of a `length`-character text shown `elapsed` seconds after it started, at
## `chars_per_second` (SettingsModel.text_chars_per_second(); 0 = the whole text at once).
static func revealed_count(length: int, elapsed: float, chars_per_second: float = CHARS_PER_SECOND) -> int:
	if chars_per_second <= 0.0:
		return maxi(length, 0)
	return clampi(floori(maxf(elapsed, 0.0) * chars_per_second), 0, maxi(length, 0))
