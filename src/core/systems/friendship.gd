class_name Friendship
extends RefCounted
## Friendship between players and NPCs (SPEC 11.8): points, hearts, gifts, presents and
## prices. Static; functions that change state say so. Per player, in PlayerState.bonds.
##
## - Points 0..MAX_POINTS; every POINTS_PER_HEART is a heart (0..MAX_HEARTS). Earned by
##   quests (QUEST_POINTS when one is turned in), jobs (JobDef.friendship), gifts and
##   trades (TRADE_POINTS per trade worth TRADE_MIN_PRICE coins, at most
##   TRADE_POINTS_A_DAY a day). A character from before friendship existed starts with
##   the points of the quests it already did.
## - Every change is `friendship_changed` {npc_id, points, change, hearts, hearts_before,
##   reason} for the player (reason: "quest", "job", "gift", "trade").
## - A gift (GiveGiftCommand, once a day per NPC): liked things give GIFT_LIKED, others
##   GIFT_OKAY, disliked ones GIFT_DISLIKED points. The dialogue moves to the NPC's
##   reaction (GIFT_NODES).
## - Presents (NpcDef.presents): on the first talk with enough hearts the NPC gives the
##   lowest one not given yet (Dialogue.open); its words are a `present` text variant.
## - Prices: HEART_DISCOUNT_PERCENT less per heart, rounded, at least 1 and never less
##   than what the shop pays for the thing.

const POINTS_PER_HEART: int = 20
const MAX_HEARTS: int = 5
const MAX_POINTS: int = POINTS_PER_HEART * MAX_HEARTS
const QUEST_POINTS: int = 10
const TRADE_POINTS: int = 1
const TRADE_MIN_PRICE: int = 5
const TRADE_POINTS_A_DAY: int = 3
const HEART_DISCOUNT_PERCENT: int = 3

const TASTE_LIKED: StringName = &"liked"
const TASTE_OKAY: StringName = &"okay"
const TASTE_DISLIKED: StringName = &"disliked"
const GIFT_POINTS: Dictionary[StringName, int] = {TASTE_LIKED: 8, TASTE_OKAY: 3, TASTE_DISLIKED: -2}
## Dialogue node with the NPC's reaction, and the emote it shows.
const GIFT_NODES: Dictionary[StringName, StringName] = {
	TASTE_LIKED: &"gift_liked", TASTE_OKAY: &"gift_okay", TASTE_DISLIKED: &"gift_disliked",
}
const GIFT_EMOTES: Dictionary[StringName, StringName] = {
	TASTE_LIKED: &"heart", TASTE_OKAY: &"happy", TASTE_DISLIKED: &"unsure",
}
const PRESENT_SOURCE: String = "present"


## The bond of `player` with NPC `npc_id`, made when there is none yet. Changes state.
static func bond_of(player: PlayerState, npc_id: StringName) -> NpcBond:
	if not player.bonds.has(npc_id):
		var bond: NpcBond = NpcBond.new()
		bond.friendship = _points_of_old_quests(player, npc_id)
		player.bonds[npc_id] = bond
	return player.bonds[npc_id]


## Friendship points of `player` with NPC `npc_id`. Pure.
static func points(player: PlayerState, npc_id: StringName) -> int:
	if player.bonds.has(npc_id):
		return player.bonds[npc_id].friendship
	return _points_of_old_quests(player, npc_id)


## Hearts (0..MAX_HEARTS) of `player` with NPC `npc_id`. Pure.
static func hearts(player: PlayerState, npc_id: StringName) -> int:
	return hearts_for(points(player, npc_id))


## Hearts for `p_points` friendship points.
static func hearts_for(p_points: int) -> int:
	@warning_ignore("integer_division")
	return clampi(p_points / POINTS_PER_HEART, 0, MAX_HEARTS)


## Changes the friendship by `amount` (kept in 0..MAX_POINTS). Changes state.
static func add(player: PlayerState, npc_id: StringName, amount: int, reason: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var bond: NpcBond = bond_of(player, npc_id)
	var before: int = bond.friendship
	bond.friendship = clampi(before + amount, 0, MAX_POINTS)
	if bond.friendship != before:
		events.append(GameEvent.new(&"friendship_changed", {"npc_id": npc_id, "points": bond.friendship,
				"change": bond.friendship - before, "hearts": hearts_for(bond.friendship),
				"hearts_before": hearts_for(before), "reason": reason}, player.id))
	return events


## Points for a trade of `price` coins on day `day` (class comment). Changes state.
static func add_for_trade(player: PlayerState, npc_id: StringName, price: int, day: int) -> Array[GameEvent]:
	var bond: NpcBond = bond_of(player, npc_id)
	if bond.trade_day != day:
		bond.trade_day = day
		bond.trade_points = 0
	if price < TRADE_MIN_PRICE or bond.trade_points >= TRADE_POINTS_A_DAY:
		return []
	bond.trade_points += TRADE_POINTS
	return add(player, npc_id, TRADE_POINTS, "trade")


## What a player with `p_hearts` hearts pays for a thing that costs `price` and that the
## shop buys for `sell_price` (class comment).
static func price_for(price: int, sell_price: int, p_hearts: int) -> int:
	if price <= 0:
		return 0
	var percent: int = 100 - HEART_DISCOUNT_PERCENT * clampi(p_hearts, 0, MAX_HEARTS)
	@warning_ignore("integer_division")
	return maxi((price * percent + 50) / 100, maxi(sell_price, 1))


## TASTE_* of the NPC for `item_id`.
static func taste_of(def: NpcDef, item_id: StringName) -> StringName:
	if def.likes.has(item_id):
		return TASTE_LIKED
	return TASTE_DISLIKED if def.dislikes.has(item_id) else TASTE_OKAY


## True when the player may still give NPC `npc_id` something today.
static func can_gift_today(state: GameState, player: PlayerState, npc_id: StringName) -> bool:
	return not player.bonds.has(npc_id) or player.bonds[npc_id].gift_day != state.clock.day


## "" when player `player_id` can give the item in inventory slot `slot` to NPC entity
## `npc_entity_id`, else the reason. Pure.
static func gift_check(state: GameState, player_id: int, npc_entity_id: int, slot: int) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	if entity == null:
		return "no such npc"
	if player.dialogue_npc != npc_entity_id:
		return "not talking to that npc"
	if not Npcs.in_dialogue_range(player, entity):
		return "out of reach"
	if slot < 0 or slot >= player.inventory.slot_count():
		return "no such slot"
	var stack: ItemStack = player.inventory.get_slot(slot)
	if stack == null:
		return "nothing to give"
	if stack.item_id == ShopDef.MONEY:
		return "coins are no gift"
	if not can_gift_today(state, player, entity.def_id):
		return "one gift a day is enough"
	return ""


## Gives one item of slot `slot`. Call only when gift_check() returned "". Events:
## `gift_given` {npc, npc_id, item, taste, points}, `friendship_changed`, `npc_emote`,
## `inventory_changed`, `dialogue_node`. Changes state.
static func give_gift(state: GameState, player_id: int, npc_entity_id: int, slot: int) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	var def: NpcDef = Npcs.def_of(entity)
	var item_id: StringName = player.inventory.get_slot(slot).item_id
	player.inventory.take(slot, 1)
	var taste: StringName = taste_of(def, item_id)
	bond_of(player, def.id).gift_day = state.clock.day
	var events: Array[GameEvent] = [GameEvent.new(&"gift_given", {"npc": npc_entity_id, "npc_id": def.id,
			"item": item_id, "taste": taste, "points": GIFT_POINTS[taste]}, player_id)]
	events.append_array(add(player, def.id, GIFT_POINTS[taste], "gift"))
	events.append(Npcs.emote_event(entity, GIFT_EMOTES[taste]))
	events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	var dialogue: DialogueDef = ContentDB.dialogue(def.dialogue)
	var node: StringName = GIFT_NODES[taste]
	if dialogue != null and dialogue.has_node(node):
		player.dialogue_node = node
		events.append(GameEvent.new(&"dialogue_node", {"npc": npc_entity_id, "npc_id": def.id, "node": node},
				player_id))
	return events


## The present NPC `def` has ready for `player` (an NpcDef.presents entry); empty for
## none. Pure.
static func due_present(player: PlayerState, def: NpcDef) -> Dictionary:
	var given: int = player.bonds[def.id].presents if player.bonds.has(def.id) else 0
	var now: int = hearts(player, def.id)
	for present: Dictionary in def.presents:
		var needed: int = NpcDef.present_hearts(present)
		if needed > given and needed <= now:
			return present
	return {}


## Gives `present`: its items (overflow at the feet) and recipes. Events: `npc_present`
## {npc_id, hearts, items, recipes}, `items_gained` (source PRESENT_SOURCE),
## `inventory_changed`. Changes state.
static func give_present(state: GameState, player: PlayerState, def: NpcDef, present: Dictionary) -> Array[GameEvent]:
	var bond: NpcBond = bond_of(player, def.id)
	bond.presents = NpcDef.present_hearts(present)
	bond.present_now = bond.presents
	var items: Dictionary[StringName, int] = NpcDef.present_items(present)
	var recipes: Array[StringName] = NpcDef.present_recipes(present)
	var gained: Dictionary = {}
	for item_id: StringName in items:
		Building.give_or_drop(state, player, item_id, items[item_id], player.position)
		gained[item_id] = items[item_id]
	for recipe_id: StringName in recipes:
		player.unlocked_recipes[recipe_id] = true
	return [
		GameEvent.new(&"npc_present", {"npc_id": def.id, "hearts": NpcDef.present_hearts(present),
				"items": gained.duplicate(), "recipes": Array(recipes)}, player.id),
		GameEvent.new(&"items_gained", {"items": gained, "source": PRESENT_SOURCE}, player.id),
		GameEvent.new(&"inventory_changed", {}, player.id),
	]


## Points the quests `player` did for `npc_id` were worth.
static func _points_of_old_quests(player: PlayerState, npc_id: StringName) -> int:
	var count: int = 0
	for quest_id: StringName in player.quests.completed:
		var def: QuestDef = ContentDB.quest(quest_id)
		if def != null and def.giver == npc_id:
			count += 1
	return mini(count * QUEST_POINTS, MAX_POINTS)
