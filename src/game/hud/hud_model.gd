class_name HudModel
extends RefCounted
## Pure helpers behind the HUD (SPEC 4.13, 8): clock text and icon, the interaction
## prompt's verb and placement, hotbar slot binding, quest objective counts, and (task
## 17b) the Q/R skill icons, the level-up toast lines and the unspent-points hint;
## (task 19a) the "Talk" verb for NPCs and hiding the prompt during a dialogue; (task
## 21) no prompt on dwellings, the NPC prompt kept clear of the bubble and name label;
## (task 22) no target brackets on dwellings either; (task 23d) the prompt placed off
## the target's bracket bounds (not its tile) with its pointer towards the target.
## Static and node-free: they read state and definitions, never change them. Tested
## headless in tests/game/test_hud_model.gd and test_level_feedback.gd.

## The clock shows minutes in steps of this many in-game minutes (10 in-game minutes =
## 5 real seconds), so the text does not change every half second.
const CLOCK_MINUTE_STEP: int = 10

const VERB_CHOP: String = "Chop"
const VERB_MINE: String = "Mine"
const VERB_PICK: String = "Pick"
const VERB_GATHER: String = "Gather"
const VERB_HARVEST: String = "Harvest"
const VERB_OPEN: String = "Open"
const VERB_CLOSE: String = "Close"
const VERB_SLEEP: String = "Sleep"
const VERB_TALK: String = "Talk"
const VERB_KNOCK: String = "Knock"
const VERB_COLLECT: String = "Collect"
const VERB_TELEPORT: String = "Teleport"
const VERB_FILL: String = "Fill"
const VERB_LOAD: String = "Load"

## Where the interaction prompt sits relative to its target (prompt_side()): above it
## (pointer under the prompt), below it (pointer over it) or to its right (pointer at
## its left edge).
const PROMPT_ABOVE: StringName = &"above"
const PROMPT_BELOW: StringName = &"below"
const PROMPT_RIGHT: StringName = &"right"
## Rows (or columns) the prompt's pointer reaches beyond the panel (SPEC 9.3: 3 px).
const PROMPT_POINTER: int = 3
## Clear pixels between the pointer's tip and the target's corner brackets.
const PROMPT_GAP: int = 1
## The prompt, pointer included, is kept this many pixels inside the screen.
const PROMPT_SCREEN_MARGIN: int = 2
## How far the corner brackets reach outside the target bounds at most (TargetOutline:
## GAP clear px, the PULSE_PX pulse, the 1 px line), and their 1 px drop shadow
## (down-right).
const BRACKET_REACH: int = TargetOutline.GAP + TargetOutline.PULSE_PX + 1
const BRACKET_SHADOW: int = 1
## The pointer's tip stays this far inside the panel's ends, so its 7 px base stays on
## the panel's edge line, clear of the cut corner pixels.
const POINTER_INSET: int = 4

## Text styles of toast lines: highlight colour, muted, normal text colour.
const STYLE_HIGHLIGHT: StringName = &"highlight"
const STYLE_MUTED: StringName = &"muted"
const STYLE_NORMAL: StringName = &"normal"
## Action of the character panel, whose key the level-up toast names.
const CHARACTER_ACTION: StringName = &"character"


## "Day N HH:MM" for `clock`, minutes rounded down to CLOCK_MINUTE_STEP.
static func clock_text(clock: ClockState) -> String:
	var minute: int = clock.minute() - clock.minute() % CLOCK_MINUTE_STEP
	return "Day %d %02d:%02d" % [clock.day, clock.hour(), minute]


## True when the clock shows the moon (dusk and night), false for the sun (dawn, day).
static func shows_moon(phase: StringName) -> bool:
	return phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT


## Verb of the interaction prompt "[E] <verb>" for an Interaction.target() result, or
## "" when the interact key does nothing there (no prompt). Mirrors
## HeldItemActions.interact_for(): a resource node is gathered (verb by the node's
## tool, see node_verb()); a crop only when mature ("Harvest"); a structure by its
## StructureDef.interact (door "Open" / "Close" by `door_open`, chest "Open", bed
## "Sleep"; walls, fences, stations and other structures without one: no prompt); an
## NPC "Talk" (TalkCommand, task 19a). An NPC dwelling has no prompt (task 21: E does
## nothing there). An animal, stump or sapling: the target's own "verb".
static func interaction_verb(target: Dictionary, door_open: bool = false) -> String:
	var kind: StringName = SerialUtil.to_string_name(target.get("kind"))
	var id: StringName = SerialUtil.to_string_name(target.get("id"))
	match kind:
		Interaction.KIND_NODE:
			return node_verb(ContentDB.node(id))
		Interaction.KIND_CROP:
			var crop: CropDef = ContentDB.crop(id)
			if crop != null and SerialUtil.to_int(target.get("stage"), 0) >= crop.final_stage():
				return VERB_HARVEST
		Interaction.KIND_STRUCTURE:
			if target.has("verb"):
				return str(target["verb"])
			return structure_verb(ContentDB.structure(id), door_open)
		Interaction.KIND_NPC:
			return VERB_TALK
		Interaction.KIND_DWELLING:
			return VERB_KNOCK if SerialUtil.to_bool(target.get("knock"), false) else ""
		Interaction.KIND_ANIMAL, Interaction.KIND_STUMP, Interaction.KIND_SAPLING:
			return str(target.get("verb", ""))
	return ""


## True when the target's corner brackets (TargetOutline, SPEC 9.2) show on an
## Interaction.target() result: on everything E acts on, not on nothing nor on an NPC
## dwelling (task 22: E does nothing there, so no brackets, like no prompt), but for its
## door while the NPC is inside (E knocks).
static func shows_outline(target: Dictionary) -> bool:
	var kind: StringName = SerialUtil.to_string_name(target.get("kind", Interaction.KIND_NONE))
	if kind == Interaction.KIND_DWELLING:
		return SerialUtil.to_bool(target.get("knock"), false)
	return kind != Interaction.KIND_NONE


## True when the interaction prompt may show for `player`: not while fainted, nor while
## in a dialogue (the dialogue box covers the HUD hotbar and E completes its text), nor
## while waiting in bed in co-op (the bed in front would still say "Sleep").
static func shows_prompt(player: PlayerState) -> bool:
	return not player.fainted and player.dialogue_npc == 0 and not player.sleeping


## Gathering verb for a resource node. NodeDef has no verb field, so it follows the
## tool: axe "Chop", pickaxe "Mine"; nodes gathered by hand "Pick" when they deplete
## to a picked bush, else "Gather" (fiber grass, clay). Unknown node: "Gather".
static func node_verb(def: NodeDef) -> String:
	if def == null:
		return VERB_GATHER
	match def.tool_kind:
		&"axe":
			return VERB_CHOP
		&"pickaxe":
			return VERB_MINE
	if def.depleted_to == NodeDef.DEPLETED_PICKED:
		return VERB_PICK
	return VERB_GATHER


## Interact verb for a structure (see interaction_verb()); "" for none / unknown.
static func structure_verb(def: StructureDef, door_open: bool) -> String:
	if def == null:
		return ""
	match def.interact:
		StructureDef.INTERACT_DOOR:
			return VERB_CLOSE if door_open else VERB_OPEN
		StructureDef.INTERACT_CHEST:
			match def.work:
				StructureDef.WORK_TURRET:
					return VERB_LOAD
				StructureDef.WORK_TROUGH:
					return VERB_FILL
			return VERB_OPEN
		StructureDef.INTERACT_COLLECT:
			return VERB_COLLECT
		StructureDef.INTERACT_TELEPORTER:
			return VERB_TELEPORT
		StructureDef.INTERACT_BED:
			return VERB_SLEEP
	return ""


## What hotbar slot `index` (inventory slot 0..Inventory.HOTBAR_SIZE - 1) shows:
## {"icon": StringName (ItemDef.icon; the item id when the item is unknown; &"" for an
## empty slot), "count": int (0 when empty)}.
static func hotbar_slot(inventory: Inventory, index: int) -> Dictionary:
	var stack: ItemStack = inventory.get_slot(index)
	if stack == null:
		return {"icon": &"", "count": 0}
	var def: ItemDef = ContentDB.item(stack.item_id)
	var icon: StringName = def.icon if def != null and not def.icon.is_empty() else stack.item_id
	return {"icon": icon, "count": stack.count}


## hotbar_slot() for every hotbar slot, in order (Inventory.HOTBAR_SIZE entries).
static func hotbar_slots(inventory: Inventory) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in Inventory.HOTBAR_SIZE:
		out.append(hotbar_slot(inventory, i))
	return out


## Count text of a quest objective: "count/need" (count capped at need), or "" for
## objectives done in one go (need <= 1), whose state shows as the done color only.
static func objective_count(count: int, need: int) -> String:
	if need <= 1:
		return ""
	return "%d/%d" % [clampi(count, 0, need), need]


## True when a quest objective is complete.
static func objective_done(count: int, need: int) -> bool:
	return count >= maxi(need, 1)


## Side of its target the interaction prompt takes (PROMPT_*), for a player facing
## `facing`: above (SPEC 9.3, the pointer under it), except where that covers the
## player or an NPC's head: below when the player faces down (the player stands above
## the target); `clear_above` (an NPC target, task 21: its quest bubble and name label
## are above it) below as well facing left or right, and to its right facing up (the
## player stands below the NPC).
static func prompt_side(facing: Vector2i, clear_above: bool = false) -> StringName:
	if clear_above:
		return PROMPT_RIGHT if facing == Vector2i.UP else PROMPT_BELOW
	return PROMPT_BELOW if facing == Vector2i.DOWN else PROMPT_ABOVE


## The direction (one of the four) in which something `offset` away lies; `fallback` for a
## thing right here.
static func direction_to(offset: Vector2, fallback: Vector2i) -> Vector2i:
	if offset.is_zero_approx():
		return fallback
	if absf(offset.x) >= absf(offset.y):
		return Vector2i.RIGHT if offset.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if offset.y > 0.0 else Vector2i.UP


## Top-left screen position of the interaction prompt panel of `size` (its pointer not
## included) for a target whose bracket bounds (TargetOutline.target_bounds(), in
## screen pixels) are `bounds`, for a player facing `facing`, inside a screen of
## `screen_size`; the side from prompt_side(). Above: the pointer's tip PROMPT_GAP px
## above the brackets' top line (BRACKET_REACH px above the bounds, so a tall oak's
## prompt sits over its crown, not on it); below: the tip PROMPT_GAP px under the
## brackets' bottom line and its shadow; right: the same beside the right brackets,
## vertically centred on the bounds. Above and below, the panel is centred on the
## bounds, and facing left or right it hangs away from the player (right-aligned to
## the bounds facing left, left-aligned facing right). Clamped so the panel and its
## pointer stay PROMPT_SCREEN_MARGIN px inside the screen. Whole pixels.
static func prompt_position(bounds: Rect2i, size: Vector2i, facing: Vector2i,
		screen_size: Vector2i, clear_above: bool = false) -> Vector2i:
	var side: StringName = prompt_side(facing, clear_above)
	var x: int = bounds.position.x + floori((bounds.size.x - size.x) / 2.0)
	if facing == Vector2i.RIGHT:
		x = bounds.position.x
	elif facing == Vector2i.LEFT:
		x = bounds.end.x - size.x
	var y: int = bounds.position.y - BRACKET_REACH - PROMPT_GAP - PROMPT_POINTER - size.y
	var low: Vector2i = Vector2i(PROMPT_SCREEN_MARGIN, PROMPT_SCREEN_MARGIN)
	var high: Vector2i = screen_size - size - low
	match side:
		PROMPT_ABOVE:
			high.y -= PROMPT_POINTER
		PROMPT_BELOW:
			y = bounds.end.y + BRACKET_REACH + BRACKET_SHADOW + PROMPT_GAP + PROMPT_POINTER
			low.y += PROMPT_POINTER
		PROMPT_RIGHT:
			x = bounds.end.x + BRACKET_REACH + BRACKET_SHADOW + PROMPT_GAP + PROMPT_POINTER
			y = bounds.position.y + floori((bounds.size.y - size.y) / 2.0)
			low.x += PROMPT_POINTER
	return Vector2i(clampi(x, low.x, maxi(high.x, low.x)), clampi(y, low.y, maxi(high.y, low.y)))


## Where the prompt's pointer tip sits along the panel edge facing the target, px from
## the panel's left (above / below) or top (right): level with the centre of `bounds`
## (the prompt panel at `pos`, `size`, on `side`), kept POINTER_INSET px inside the
## panel's ends.
static func prompt_pointer(bounds: Rect2i, pos: Vector2i, size: Vector2i, side: StringName) -> int:
	if side == PROMPT_RIGHT:
		var cy: int = bounds.position.y + (bounds.size.y >> 1) - pos.y
		return clampi(cy, POINTER_INSET, maxi(size.y - 1 - POINTER_INSET, POINTER_INSET))
	var cx: int = bounds.position.x + (bounds.size.x >> 1) - pos.x
	return clampi(cx, POINTER_INSET, maxi(size.x - 1 - POINTER_INSET, POINTER_INSET))


## Icon key (SkillDef.icon, for UiAssets.skill_icon) of the skill in a Q/R slot; &"" for
## an empty slot or an unknown skill.
static func skill_icon_key(skill_id: StringName) -> StringName:
	if skill_id.is_empty():
		return &""
	var skill: SkillDef = ContentDB.skill(skill_id)
	return &"" if skill == null else skill.icon


## Lines of the level-up toast: "Level N!" (highlight) when `level` > 0, then
## "+P stat points (K)" (muted) when `points` > 0, then "New skill: <name>" (normal
## text) per name in `skills`. [{text, style: STYLE_*}].
static func level_up_lines(level: int, points: int, skills: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level > 0:
		out.append({"text": "Level %d!" % level, "style": STYLE_HIGHLIGHT})
	if points > 0:
		out.append({"text": "+%d stat point%s (%s)" % [points, "" if points == 1 else "s", KeyNames.of(CHARACTER_ACTION)],
				"style": STYLE_MUTED})
	for skill_name: String in skills:
		out.append({"text": skill_unlocked_text(skill_name), "style": STYLE_NORMAL})
	return out


## "New skill: <name>".
static func skill_unlocked_text(skill_name: String) -> String:
	return "New skill: %s" % skill_name


## Text after "[K]" in the unspent-points hint: "N stat points" ("1 stat point"); ""
## for none (the hint is hidden).
static func points_hint_text(points: int) -> String:
	if points <= 0:
		return ""
	return "%d stat point%s" % [points, "" if points == 1 else "s"]
