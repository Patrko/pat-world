class_name PortraitMood
extends RefCounted
## Which face an NPC makes in the talk window (SPEC 11.8). Static and pure.
##
## mood_of(): happy after a liked gift, a finished job or quest, and when it hands over a
## present; grumpy after a disliked gift and when a knock got it out of bed; else neutral.
## frame_at(): while the text types the mouth opens and closes over that face; a neutral
## face at rest blinks now and then.

const BLINK_EVERY_SECONDS: float = 3.4
const BLINK_SECONDS: float = 0.12
const TALK_SECONDS: float = 0.11
## Dialogue nodes after something was handed in end with this (job_done, firewood_done).
const DONE_SUFFIX: String = "_done"


## Portraits.NEUTRAL / HAPPY / GRUMPY for `player`, who is at node `node` of its talk with
## NPC entity `npc`.
static func mood_of(player: PlayerState, npc: EntityState, node: StringName) -> StringName:
	if node == Friendship.GIFT_NODES[Friendship.TASTE_LIKED] or String(node).ends_with(DONE_SUFFIX):
		return Portraits.HAPPY
	if node == Friendship.GIFT_NODES[Friendship.TASTE_DISLIKED]:
		return Portraits.GRUMPY
	if npc == null:
		return Portraits.NEUTRAL
	if player != null and player.bonds.has(npc.def_id) and player.bonds[npc.def_id].present_now > 0:
		return Portraits.HAPPY
	return Portraits.GRUMPY if NpcLife.is_woken(npc) else Portraits.NEUTRAL


## The Portraits frame of a face with `mood` at `seconds` since the talk began.
static func frame_at(mood: StringName, typing: bool, seconds: float) -> StringName:
	if typing:
		return Portraits.TALK if fposmod(seconds, 2.0 * TALK_SECONDS) < TALK_SECONDS else mood
	if mood == Portraits.NEUTRAL and fposmod(seconds, BLINK_EVERY_SECONDS) > BLINK_EVERY_SECONDS - BLINK_SECONDS:
		return Portraits.BLINK
	return mood
