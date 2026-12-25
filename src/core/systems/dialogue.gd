class_name Dialogue
extends RefCounted
## Dialogue rules (SPEC 4.11): which choices a player is offered, whether a choice may
## be taken, what its actions do, and the text helper for views. Static; apply_actions()
## changes state, the rest is pure. Data format: DialogueDef.
##
## A player talks to one NPC at a time (PlayerState.dialogue_npc / dialogue_node). A
## choice is offered when all its conditions hold. Taking it (DialogueChoiceCommand)
## also needs every action to be possible (actions_check): start_quest -> the quest is
## available; turn_in_quest -> ready, items there; open_shop -> a shop exists. Actions
## run in order; their events: start_quest / turn_in_quest -> Quests.start /
## Quests.turn_in; open_shop -> `shop_opened` {npc, shop}; give_item -> the item into
## the inventory (overflow at the feet), `items_gained` {items, source: "dialogue"},
## `inventory_changed`; set_flag -> no event; take_job / turn_in_job / drop_job ->
## Jobs.take / turn_in / drop; end -> the dialogue closes.
##
## An open shop is remembered (PlayerState.trading_npc, see Trading).

const ITEM_SOURCE: String = "dialogue"
## NPC whose dwelling {<npc>_dir} directions are measured from by default.
const DIRECTIONS_FROM: StringName = &"hermit"
const _DIRECTION_WORDS: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west",
	"north", "north-east"]


## The dialogue of NPC entity `entity` (via NpcDef.dialogue), or null.
static func dialogue_of(entity: EntityState) -> DialogueDef:
	var def: NpcDef = Npcs.def_of(entity)
	return null if def == null else ContentDB.dialogue(def.dialogue)


## Starts the talk of `player` with `entity`, which has a dialogue: at its start node, an
## open shop closes, the NPC knows the player now, turns to it and counts as found, and
## hands over a present it has ready. Events: `shop_closed`, `npc_found`,
## `dialogue_opened` {npc, npc_id, node}, Friendship.give_present. Changes state.
static func open(state: GameState, player: PlayerState, entity: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player.trading_npc != 0:
		events.append(Trading.close(player))
	var dialogue: DialogueDef = dialogue_of(entity)
	player.dialogue_npc = entity.id
	player.dialogue_node = dialogue.start
	entity.facing = NpcSystem.facing_toward(player.position - entity.position, entity.facing)
	var def: NpcDef = Npcs.def_of(entity)
	var bond: NpcBond = Friendship.bond_of(player, def.id)
	bond.met = true
	bond.present_now = 0
	events.append_array(Npcs.mark_found(state, player, entity))
	events.append(GameEvent.new(&"dialogue_opened", {"npc": entity.id, "npc_id": entity.def_id,
			"node": dialogue.start}, player.id))
	var present: Dictionary = Friendship.due_present(player, def)
	if not present.is_empty():
		events.append_array(Friendship.give_present(state, player, def, present))
	return events


## True when condition `cond` (DialogueDef format) holds for `player`.
static func condition_met(state: GameState, player: PlayerState, cond: Dictionary) -> bool:
	match DialogueDef.type_of(cond):
		DialogueDef.CONDITION_QUEST:
			return Quests.has_status(player, SerialUtil.to_string_name(cond.get("quest")),
					SerialUtil.to_string_name(cond.get("state")))
		DialogueDef.CONDITION_HAS_ITEM:
			return player.inventory.has(SerialUtil.to_string_name(cond.get("item")),
					maxi(SerialUtil.to_int(cond.get("count"), 1), 1))
		DialogueDef.CONDITION_NPC_FOUND:
			return player.found_npcs.has(SerialUtil.to_string_name(cond.get("npc")))
		DialogueDef.CONDITION_BOSS_DEFEATED:
			return state.world.is_boss_defeated(SerialUtil.to_string_name(cond.get("boss"))) \
					== SerialUtil.to_bool(cond.get("value"), true)
		DialogueDef.CONDITION_BOSS_BACK:
			return LairBoss.is_back(state, ContentDB.enemy(SerialUtil.to_string_name(cond.get("boss")))) \
					== SerialUtil.to_bool(cond.get("value"), true)
		DialogueDef.CONDITION_LEVEL:
			return player.level >= SerialUtil.to_int(cond.get("min"), 1)
		DialogueDef.CONDITION_FLAG:
			var flag_set: bool = player.quests.flags.has(SerialUtil.to_string_name(cond.get("flag")))
			return flag_set == SerialUtil.to_bool(cond.get("set"), true)
		DialogueDef.CONDITION_PLACE:
			return place_rect(state, SerialUtil.to_string_name(cond.get("place"))).has_area()
	return _mood_met(state, player, cond)


## The conditions about friendship, the day and how the player looks.
static func _mood_met(state: GameState, player: PlayerState, cond: Dictionary) -> bool:
	var npc_id: StringName = SerialUtil.to_string_name(cond.get("npc"))
	var wanted: bool = SerialUtil.to_bool(cond.get("value"), true)
	var below: int = SerialUtil.to_int(cond.get("below"), 0)
	match DialogueDef.type_of(cond):
		DialogueDef.CONDITION_FRIENDSHIP:
			return Friendship.hearts(player, npc_id) >= SerialUtil.to_int(cond.get("min"), 1)
		DialogueDef.CONDITION_PRESENT:
			return player.bonds.has(npc_id) \
					and player.bonds[npc_id].present_now == SerialUtil.to_int(cond.get("hearts"), -1)
		DialogueDef.CONDITION_JOB:
			return Jobs.status(state, player, npc_id) == SerialUtil.to_string_name(cond.get("state"))
		DialogueDef.CONDITION_WOKEN:
			return NpcLife.is_woken(Npcs.entity_of(state, npc_id)) == wanted
		DialogueDef.CONDITION_TIME:
			return _hour_in(state.clock.hour(), SerialUtil.to_int(cond.get("from"), 0), SerialUtil.to_int(cond.get("to"), 24))
		DialogueDef.CONDITION_SKY:
			return Npcs.sky_of(state, player) == SerialUtil.to_string_name(cond.get("is"))
		DialogueDef.CONDITION_BLOOD_MOON:
			var nights: int = Npcs.blood_moon_in(state)
			return nights >= 0 and nights <= SerialUtil.to_int(cond.get("within"), 0)
		DialogueDef.CONDITION_WEARS:
			return player.equipment.values().has(SerialUtil.to_string_name(cond.get("item"))) == wanted
		DialogueDef.CONDITION_HOLDS:
			var held: ItemStack = player.inventory.get_slot(player.hotbar_index)
			var held_id: StringName = &"" if held == null else held.item_id
			return (held_id == SerialUtil.to_string_name(cond.get("item"))) == wanted
		DialogueDef.CONDITION_PET:
			return Npcs.has_pet(state, player) == wanted
		DialogueDef.CONDITION_HURT:
			return player.hp * 100 < player.max_hp * below
		DialogueDef.CONDITION_HUNGRY:
			return player.hunger < float(below)
		DialogueDef.CONDITION_DAY:
			return state.clock.day >= SerialUtil.to_int(cond.get("min"), 1)
		DialogueDef.CONDITION_DAY_MOD:
			return state.clock.day % maxi(SerialUtil.to_int(cond.get("every"), 2), 1) == SerialUtil.to_int(cond.get("is"), 0)
	return false


static func _hour_in(hour: int, from: int, to: int) -> bool:
	return (hour >= from and hour < to) if from <= to else (hour >= from or hour < to)


## True when every condition of `entry` (a choice or a text variant) holds for `player`.
static func conditions_met(state: GameState, player: PlayerState, entry: Dictionary) -> bool:
	for cond: Dictionary in DialogueDef.conditions_of(entry):
		if not condition_met(state, player, cond):
			return false
	return true


## True when `choice` is offered to `player`: every condition of it holds.
static func choice_offered(state: GameState, player: PlayerState, choice: Dictionary) -> bool:
	return conditions_met(state, player, choice)


## The text (raw) node `n` shows `player`: its first variant whose conditions hold, else
## its own text; the job tokens of its speaker are filled in (Jobs.fill_text).
static func node_text(state: GameState, player: PlayerState, n: Dictionary) -> String:
	for variant: Dictionary in DialogueDef.variants_of(n):
		if conditions_met(state, player, variant):
			return Jobs.fill_text(state, player, DialogueDef.speaker_of(n), DialogueDef.text_of(variant))
	return Jobs.fill_text(state, player, DialogueDef.speaker_of(n), DialogueDef.text_of(n))


## The choices of node `node_id` of `dialogue` offered to `player`, in order:
## [{index: int (choice index in the node), text: String (raw; see format()),
## next: StringName}].
static func offered_choices(state: GameState, player: PlayerState, dialogue: DialogueDef,
		node_id: StringName) -> Array:
	var out: Array = []
	if dialogue == null:
		return out
	var choices: Array[Dictionary] = DialogueDef.choices_of(dialogue.node(node_id))
	for i: int in choices.size():
		if choice_offered(state, player, choices[i]):
			out.append({"index": i, "text": DialogueDef.choice_text(choices[i]),
					"next": DialogueDef.choice_next(choices[i])})
	return out


## The player's open dialogue for views: {npc: entity id, npc_id, node: node id,
## speaker, text (raw), choices: offered_choices()}; empty when it talks to nobody.
static func current(state: GameState, player_id: int) -> Dictionary:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.dialogue_npc == 0:
		return {}
	var entity: EntityState = Npcs.npc_entity(state, player.dialogue_npc)
	var dialogue: DialogueDef = dialogue_of(entity)
	if dialogue == null:
		return {}
	var n: Dictionary = dialogue.node(player.dialogue_node)
	return {
		"npc": entity.id, "npc_id": entity.def_id, "node": player.dialogue_node,
		"speaker": DialogueDef.speaker_of(n), "text": node_text(state, player, n),
		"choices": offered_choices(state, player, dialogue, player.dialogue_node),
	}


## Shop an open_shop action opens for NPC `npc_def`: its "shop" or the NPC's own.
static func shop_of_action(action: Dictionary, npc_def: NpcDef) -> StringName:
	var shop: StringName = SerialUtil.to_string_name(action.get("shop"))
	if shop.is_empty() and npc_def != null:
		shop = npc_def.shop
	return shop


## "" when every action can be applied for `player_id` talking to `entity`, else the
## reason. Pure.
static func actions_check(state: GameState, player_id: int, entity: EntityState, actions: Array[Dictionary]) -> String:
	for action: Dictionary in actions:
		var reason: String = ""
		match DialogueDef.type_of(action):
			DialogueDef.ACTION_START_QUEST:
				reason = Quests.start_check(state, player_id, SerialUtil.to_string_name(action.get("quest")))
			DialogueDef.ACTION_TURN_IN_QUEST:
				reason = Quests.turn_in_check(state, player_id, SerialUtil.to_string_name(action.get("quest")))
			DialogueDef.ACTION_OPEN_SHOP:
				if ContentDB.shop(shop_of_action(action, Npcs.def_of(entity))) == null:
					reason = "no shop"
			DialogueDef.ACTION_GIVE_ITEM:
				if ContentDB.item(SerialUtil.to_string_name(action.get("item"))) == null:
					reason = "unknown item"
			DialogueDef.ACTION_TAKE_JOB:
				reason = Jobs.take_check(state, player_id, entity.def_id)
			DialogueDef.ACTION_TURN_IN_JOB:
				reason = Jobs.turn_in_check(state, player_id, entity.def_id)
			DialogueDef.ACTION_DROP_JOB:
				reason = Jobs.drop_check(state, player_id, entity.def_id)
		if not reason.is_empty():
			return reason
	return ""


## True when `actions` contain an end action.
static func ends(actions: Array[Dictionary]) -> bool:
	for action: Dictionary in actions:
		if DialogueDef.type_of(action) == DialogueDef.ACTION_END:
			return true
	return false


## Applies `actions` in order (class comment). Call only when actions_check() returned
## "". Changes state.
static func apply_actions(state: GameState, player_id: int, entity: EntityState,
		actions: Array[Dictionary]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	for action: Dictionary in actions:
		match DialogueDef.type_of(action):
			DialogueDef.ACTION_START_QUEST:
				events.append_array(Quests.start(state, player_id, SerialUtil.to_string_name(action.get("quest"))))
			DialogueDef.ACTION_TURN_IN_QUEST:
				events.append_array(Quests.turn_in(state, player_id, SerialUtil.to_string_name(action.get("quest"))))
			DialogueDef.ACTION_OPEN_SHOP:
				player.trading_npc = entity.id
				events.append(GameEvent.new(&"shop_opened", {"npc": entity.id,
						"shop": shop_of_action(action, Npcs.def_of(entity))}, player_id))
			DialogueDef.ACTION_GIVE_ITEM:
				var item_id: StringName = SerialUtil.to_string_name(action.get("item"))
				var count: int = maxi(SerialUtil.to_int(action.get("count"), 1), 1)
				Building.give_or_drop(state, player, item_id, count, player.position)
				events.append(GameEvent.new(&"items_gained", {"items": {item_id: count}, "source": ITEM_SOURCE},
						player_id))
				events.append(GameEvent.new(&"inventory_changed", {}, player_id))
			DialogueDef.ACTION_SET_FLAG:
				player.quests.flags[SerialUtil.to_string_name(action.get("flag"))] = true
			DialogueDef.ACTION_TAKE_JOB:
				events.append_array(Jobs.take(state, player_id, entity.def_id))
			DialogueDef.ACTION_TURN_IN_JOB:
				events.append_array(Jobs.turn_in(state, player_id, entity.def_id))
			DialogueDef.ACTION_DROP_JOB:
				events.append_array(Jobs.drop(state, player_id, entity.def_id))
	return events


## Footprint of `place` (a dwelling or lair id) on this world's map; an empty Rect2i when
## the map does not have it.
static func place_rect(state: GameState, place: StringName) -> Rect2i:
	var map: WorldMap = state.world.map
	if map == null:
		return Rect2i()
	return map.lair_rect(place) if WorldGen.LAIR_IDS.has(place) else map.dwellings.get(place, Rect2i())


## `text` with its {<place>_dir} tokens (place: a dwelling or lair id, see
## QuestDef.REACH_PLACES) replaced by the compass direction (e.g. "north-east") from
## `from_npc`'s dwelling to that dwelling or lair; "somewhere" when either is not on the
## map. Other text is kept as is. Pure; for views.
static func format(state: GameState, text: String, from_npc: StringName = DIRECTIONS_FROM) -> String:
	if not text.contains("{"):
		return text
	var out: String = text
	var from: Rect2i = place_rect(state, from_npc)
	for place: StringName in QuestDef.REACH_PLACES:
		var token: String = "{%s_dir}" % place
		if not out.contains(token):
			continue
		var word: String = "somewhere"
		var target: Rect2i = place_rect(state, place)
		if target.has_area() and from.has_area():
			word = direction_word(WorldGen.rect_center(from), WorldGen.rect_center(target))
		out = out.replace(token, word)
	return out


## Compass word (8 directions; y grows southwards) for going from `from` to `to`;
## "here" when they are the same point.
static func direction_word(from: Vector2, to: Vector2) -> String:
	var d: Vector2 = to - from
	if d == Vector2.ZERO:
		return "here"
	var sector: int = posmod(roundi(d.angle() / (PI / 4.0)), 8)
	return _DIRECTION_WORDS[sector]
