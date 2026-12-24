class_name NpcRules
extends RefCounted
## Pure view decisions for NPCs on the map (task 19b): the quest bubble, the name label
## distance and fade, the per-NPC idle desync, the talk loop, bobs and the trader's
## arrive / leave fades. No nodes, never changes state; quest and dialogue facts come
## from the core statics (Dialogue, Quests).
##
## Bubble (bubble_for): over an NPC whose dialogue offers player `player_id` a choice
## that turns a quest or a job in ("?", BUBBLE_TURN_IN) or starts a quest ("!", BUBBLE_OFFER): the
## choice's conditions hold (Dialogue.choice_offered) and its actions can run
## (Dialogue.actions_check), so the bubble shows exactly what talking would allow.
## Turn-in wins over offer. None while that player is in a dialogue with the NPC.
##
## Name label: wanted within LABEL_SHOW_PX of the player (feet centres), kept until
## LABEL_HIDE_PX (hysteresis, so it does not flicker on the edge); its alpha moves
## linearly toward 1 / 0 over LABEL_FADE_SECONDS.

const BUBBLE_NONE: StringName = &""
const BUBBLE_OFFER: StringName = &"offer"
const BUBBLE_TURN_IN: StringName = &"turn_in"

const LABEL_SHOW_PX: float = 3.0 * WorldMap.TILE_SIZE
const LABEL_HIDE_PX: float = 3.5 * WorldMap.TILE_SIZE
const LABEL_FADE_SECONDS: float = 0.2

## Idle breathing rate of NPCs (the sheets' 2 idle frames): slower than the player's.
const IDLE_FPS: float = 1.25
## Fallback idle (a sheet with a single idle frame): 1 px bob, this period.
const IDLE_BOB_PERIOD_SECONDS: float = 1.5
## Talk loop: seconds per talk frame (mouth / hand), or per 1 px nod without talk frames.
const TALK_FRAME_SECONDS: float = 0.3
## Bubble bob: 1 px, this period.
const BUBBLE_BOB_PERIOD_SECONDS: float = 1.0

## Wandering trader: fade in after the arrival puff, fade out after the leaving puff
## (the ghost is freed when the fade-out ends).
const ARRIVE_FADE_SECONDS: float = 0.35
const LEAVE_FADE_SECONDS: float = 0.5


## BUBBLE_TURN_IN / BUBBLE_OFFER / BUBBLE_NONE for NPC entity `entity` and player
## `player_id` (class comment).
static func bubble_for(state: GameState, player_id: int, entity: EntityState) -> StringName:
	if state == null or entity == null or entity.kind != EntityState.KIND_NPC:
		return BUBBLE_NONE
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.dialogue_npc == entity.id:
		return BUBBLE_NONE
	var dialogue: DialogueDef = Dialogue.dialogue_of(entity)
	if dialogue == null:
		return BUBBLE_NONE
	var offer: bool = false
	for n: Dictionary in dialogue.nodes:
		for choice: Dictionary in DialogueDef.choices_of(n):
			var actions: Array[Dictionary] = DialogueDef.actions_of(choice)
			var kind: StringName = quest_action_kind(actions)
			if kind == BUBBLE_NONE or (kind == BUBBLE_OFFER and offer):
				continue
			if not Dialogue.choice_offered(state, player, choice):
				continue
			if not Dialogue.actions_check(state, player_id, entity, actions).is_empty():
				continue
			if kind == BUBBLE_TURN_IN:
				return BUBBLE_TURN_IN
			offer = true
	return BUBBLE_OFFER if offer else BUBBLE_NONE


## BUBBLE_TURN_IN when `actions` turn a quest or a job in, else BUBBLE_OFFER when they start
## one, else BUBBLE_NONE.
static func quest_action_kind(actions: Array[Dictionary]) -> StringName:
	var kind: StringName = BUBBLE_NONE
	for action: Dictionary in actions:
		var type: StringName = DialogueDef.type_of(action)
		if type == DialogueDef.ACTION_TURN_IN_QUEST or type == DialogueDef.ACTION_TURN_IN_JOB:
			return BUBBLE_TURN_IN
		if type == DialogueDef.ACTION_START_QUEST:
			kind = BUBBLE_OFFER
	return kind


## Glyph drawn for bubble `kind` ("" for none).
static func bubble_text(kind: StringName) -> String:
	if kind == BUBBLE_TURN_IN:
		return "?"
	if kind == BUBBLE_OFFER:
		return "!"
	return ""


## Distance between the feet centres of two feet positions (as Npcs.distance).
static func feet_distance(a: Vector2, b: Vector2) -> float:
	return Interaction.feet_center(a).distance_to(Interaction.feet_center(b))


## True when the name label should show at `distance_px` (`shown`: it is showing now).
static func label_wanted(distance_px: float, shown: bool) -> bool:
	return distance_px <= (LABEL_HIDE_PX if shown else LABEL_SHOW_PX)


## `alpha` moved toward 1 (`wanted`) or 0 by `delta` over a full fade of `seconds`.
static func fade_toward(alpha: float, wanted: bool, delta: float, seconds: float) -> float:
	var step: float = 1.0 if seconds <= 0.0 else delta / seconds
	return clampf(alpha + (step if wanted else -step), 0.0, 1.0)


## Stable phase in [0, 1) for entity `entity_id`, so NPCs set up together do not
## breathe or bob in step (golden-ratio spread of the id).
static func phase_of(entity_id: int) -> float:
	return fposmod(float(entity_id) * 0.6180339887, 1.0)


## Whole-pixel 1 px bob at `time_s`: -1 (up) for the first half of each `period_s`
## (shifted by `phase` in periods), else 0.
static func bob_offset(time_s: float, period_s: float, phase: float) -> int:
	if period_s <= 0.0:
		return 0
	return -1 if fposmod(time_s / period_s + phase, 1.0) < 0.5 else 0


## The talk loop runs while the NPC is in a dialogue with the player and, when the
## reveal state is known (`reveal_known`), only while its text is still revealing.
static func talk_wanted(in_dialogue: bool, reveal_known: bool, revealing: bool) -> bool:
	return in_dialogue and (revealing or not reveal_known)


## Opacity `elapsed_s` after the trader arrived (0 -> 1 over ARRIVE_FADE_SECONDS).
static func arrive_alpha(elapsed_s: float) -> float:
	return clampf(elapsed_s / ARRIVE_FADE_SECONDS, 0.0, 1.0)


## Opacity `elapsed_s` after the trader left (1 -> 0 over LEAVE_FADE_SECONDS).
static func leave_alpha(elapsed_s: float) -> float:
	return clampf(1.0 - elapsed_s / LEAVE_FADE_SECONDS, 0.0, 1.0)
