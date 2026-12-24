class_name FriendInfo
extends RefCounted
## Friendship in words and half hearts, for the talk and trade windows (SPEC 11.8). Static
## and pure; the rules are in Friendship.

const HALVES: int = Friendship.MAX_HEARTS * 2


## Half hearts shown for `points`: 0..HALVES.
static func halves(points: int) -> int:
	@warning_ignore("integer_division")
	return clampi(points * 2 / Friendship.POINTS_PER_HEART, 0, HALVES)


## "3 of 5 hearts: prices 9 % lower"; somebody without a shop, or without a heart yet, has
## no lower prices to tell about.
static func text(npc_id: StringName, points: int) -> String:
	var hearts: int = Friendship.hearts_for(points)
	var out: String = "%d of %d hearts: " % [hearts, Friendship.MAX_HEARTS]
	var def: NpcDef = ContentDB.npc(npc_id)
	if def != null and not def.shop.is_empty() and hearts > 0:
		return out + "prices %d %% lower" % (hearts * Friendship.HEART_DISCOUNT_PERCENT)
	if hearts >= Friendship.MAX_HEARTS:
		return out + "best friends"
	return out + "gifts and jobs add more"
