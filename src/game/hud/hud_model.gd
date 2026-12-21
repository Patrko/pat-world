class_name HudModel
extends RefCounted
## Pure helpers behind the HUD (SPEC 4.13, 8): clock text and icon, the interaction
## prompt's verb and placement, hotbar slot binding, quest objective counts, and (task
## 17b) the Q/R skill icons, the level-up toast lines and the unspent-points hint;
## (task 19a) the "Talk" verb for NPCs and hiding the prompt during a dialogue; (task
## 21) no prompt on dwellings, the NPC prompt kept clear of the bubble and name label;
## (task 22) no target outline on dwellings either.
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

## Pixels between the interaction prompt and its tile.
const PROMPT_GAP: int = 2
## The prompt is kept this many pixels inside the screen.
const PROMPT_SCREEN_MARGIN: int = 2

const _TILE: int = WorldMap.TILE_SIZE

## Text styles of toast lines: highlight colour, muted, normal text colour.
const STYLE_HIGHLIGHT: StringName = &"highlight"
const STYLE_MUTED: StringName = &"muted"
const STYLE_NORMAL: StringName = &"normal"
## Key of the character panel, named in the level-up toast and the points hint.
const CHARACTER_KEY: String = "K"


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
## nothing there).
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
			return structure_verb(ContentDB.structure(id), door_open)
		Interaction.KIND_NPC:
			return VERB_TALK
	return ""


## True when the gold target outline (TargetOutline) shows on an Interaction.target()
## result: on everything E acts on, not on nothing nor on an NPC dwelling (task 22:
## E does nothing there, so no outline, like no prompt).
static func shows_outline(target: Dictionary) -> bool:
	var kind: StringName = SerialUtil.to_string_name(target.get("kind", Interaction.KIND_NONE))
	return kind != Interaction.KIND_NONE and kind != Interaction.KIND_DWELLING


## True when the interaction prompt may show for `player`: not while fainted, nor while
## in a dialogue (the dialogue box covers the HUD hotbar and E completes its text).
static func shows_prompt(player: PlayerState) -> bool:
	return not player.fainted and player.dialogue_npc == 0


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
			return VERB_OPEN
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


## Top-left screen position of the interaction prompt of `size` for the target tile
## whose top-left corner is at `tile_screen` (screen pixels), for a player facing
## `facing`, inside a screen of `screen_size`. Above the tile, centred on it, PROMPT_GAP
## px away; it moves aside so it never covers the player: below the tile when the
## player faces down (the player stands above it), and when facing left/right it
## hangs away from the player (right-aligned to the tile facing left, left-aligned
## facing right). `clear_above` (an NPC target, task 21): the space above the tile
## holds the NPC's head, quest bubble and name label, so the prompt never goes there:
## below the tile facing down, left or right (aligned as above), and facing up (the
## player stands below the NPC) beside the tile on the right, PROMPT_GAP px away and
## vertically centred on it. Clamped PROMPT_SCREEN_MARGIN px inside the screen. Whole
## pixels.
static func prompt_position(tile_screen: Vector2i, size: Vector2i, facing: Vector2i,
		screen_size: Vector2i, clear_above: bool = false) -> Vector2i:
	var x: int = tile_screen.x + floori((_TILE - size.x) / 2.0)
	if facing == Vector2i.RIGHT:
		x = tile_screen.x
	elif facing == Vector2i.LEFT:
		x = tile_screen.x + _TILE - size.x
	var y: int = tile_screen.y - PROMPT_GAP - size.y
	if facing == Vector2i.DOWN or (clear_above and facing != Vector2i.UP):
		y = tile_screen.y + _TILE + PROMPT_GAP
	elif clear_above:
		x = tile_screen.x + _TILE + PROMPT_GAP
		y = tile_screen.y + floori((_TILE - size.y) / 2.0)
	var low: Vector2i = Vector2i(PROMPT_SCREEN_MARGIN, PROMPT_SCREEN_MARGIN)
	var high: Vector2i = screen_size - size - low
	return Vector2i(clampi(x, low.x, maxi(high.x, low.x)), clampi(y, low.y, maxi(high.y, low.y)))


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
		out.append({"text": "+%d stat point%s (%s)" % [points, "" if points == 1 else "s", CHARACTER_KEY],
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
