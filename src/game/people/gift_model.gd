class_name GiftModel
extends RefCounted
## What the talk window offers to give away (SPEC 11.8). Static and pure; the rules are
## Friendship.gift_check().
##
## "Give a gift" stands under the choices of the first node of a talk. It opens the gift
## strip: one row of what the player carries (no coins), PAGE per page. With more than one
## page the last key turns the page, so a page then has one place less.

const LABEL: String = "Give a gift"
const GIVEN_TODAY: String = "One gift a day"
const NOTHING: String = "Nothing to give"
const PAGE: int = 8


## {shown: bool, enabled: bool, reason: String} for `player_id`'s talk; `reason` says why
## not.
static func offer(state: GameState, player_id: int) -> Dictionary:
	var player: PlayerState = state.players.get(player_id, null)
	var npc: EntityState = null if player == null else Npcs.npc_entity(state, player.dialogue_npc)
	var dialogue: DialogueDef = null if npc == null else Dialogue.dialogue_of(npc)
	if dialogue == null or player.dialogue_node != dialogue.start:
		return {"shown": false, "enabled": false, "reason": ""}
	var reason: String = ""
	if not Friendship.can_gift_today(state, player, npc.def_id):
		reason = GIVEN_TODAY
	elif slots(player).is_empty():
		reason = NOTHING
	return {"shown": true, "enabled": reason.is_empty(), "reason": reason}


## The inventory slots of `player` with something to give, in order.
static func slots(player: PlayerState) -> Array[int]:
	var out: Array[int] = []
	for i: int in player.inventory.slot_count():
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and stack.item_id != ShopDef.MONEY:
			out.append(i)
	return out


## Places for things on one page when there are `count` in all.
static func per_page(count: int) -> int:
	return PAGE if count <= PAGE else PAGE - 1


static func page_count(count: int) -> int:
	return maxi(ceili(float(count) / float(per_page(count))), 1)


## The part of `all` on page `page` (wraps around).
static func page_of(all: Array[int], page: int) -> Array[int]:
	var size: int = per_page(all.size())
	var first: int = posmod(page, page_count(all.size())) * size
	return all.slice(first, first + size)
