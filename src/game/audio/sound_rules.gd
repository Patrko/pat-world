class_name SoundRules
extends RefCounted
## Which effect an event, a panel command or a button makes (SPEC 10.1), and which
## campfires crackle. Pure and static; AudioDirector and UiSounds do the playing.

## command_effect() for a command whose event makes the sound (or that needs none):
## the button that sent it stays quiet too.
const HANDLED: StringName = &"handled"
const _COMMANDS: Dictionary[StringName, StringName] = {
	&"move_item": SoundBank.INVENTORY_MOVE,
	&"split_stack": SoundBank.INVENTORY_MOVE,
	&"drop_item": SoundBank.INVENTORY_MOVE,
	&"container_move": SoundBank.INVENTORY_MOVE,
	&"equip": SoundBank.INVENTORY_MOVE,
	&"unequip": SoundBank.INVENTORY_MOVE,
	&"spend_stat_point": SoundBank.UI_CONFIRM,
	&"assign_skill": SoundBank.UI_CONFIRM,
	&"track_quest": SoundBank.UI_CONFIRM,
	&"dialogue_choice": SoundBank.UI_CONFIRM,
	&"craft": HANDLED,
	&"trade": HANDLED,
	&"close_dialogue": HANDLED,
	&"close_shop": HANDLED,
	&"give_gift": HANDLED,
}
## Button captions that go back instead of forward.
const _BACK_CAPTIONS: Array[String] = ["Back", "Cancel", "Close", "No"]
## Characters of dialogue text per blip.
const BLIP_CHARS: int = 3


## A gathering hit on `node`: chop (axe), mine (pickaxe) or pluck.
static func gather_effect(node: NodeDef) -> StringName:
	if node != null:
		if node.tool_kind == &"axe":
			return SoundBank.CHOP
		if node.tool_kind == &"pickaxe":
			return SoundBank.MINE
	return SoundBank.PLUCK


## A gathered-out node: things that need a tool come down, plants are just plucked.
static func depleted_effect(node: NodeDef) -> StringName:
	return SoundBank.PLUCK if gather_effect(node) == SoundBank.PLUCK else SoundBank.NODE_DEPLETED


## A swing with an attack style (ItemDef.STYLE_*): staffs sound like a skill, what is thrown
## like a swing.
static func swing_effect(style: StringName, ranged: bool) -> StringName:
	if style in [ItemDef.STYLE_FIREBALL, ItemDef.STYLE_SHARDS, ItemDef.STYLE_LIGHTNING]:
		return SoundBank.SKILL
	if style in [ItemDef.STYLE_BOMB, ItemDef.STYLE_BOOMERANG]:
		return SoundBank.SWING
	return SoundBank.BOW if ranged else SoundBank.SWING


## What a panel command sounds like when it is sent; HANDLED = its event does it, &"" =
## none known.
static func command_effect(command: StringName) -> StringName:
	return _COMMANDS.get(command, &"")


static func button_effect(caption: String) -> StringName:
	return SoundBank.UI_BACK if _BACK_CAPTIONS.has(caption) else SoundBank.UI_CONFIRM


## The sound of the open panel changing from `from` to `to` (PanelRules ids). Chests and
## dialogues (also when one leads into the trade window) have their own sounds.
static func panel_effect(from: StringName, to: StringName) -> StringName:
	if to == PanelRules.CHEST or to == PanelRules.DIALOGUE or from == PanelRules.DIALOGUE:
		return &""
	return SoundBank.UI_BACK if to == PanelRules.NONE else SoundBank.UI_CONFIRM


## True when typing went from `before` to `now` characters past another BLIP_CHARS.
static func blips(before: int, now: int) -> bool:
	return now > before and floori(float(now) / BLIP_CHARS) > floori(float(before) / BLIP_CHARS)


## Index in `tiles` of the campfire nearest to `at` (world px) within hearing, leaving out
## index `except`; -1 = none.
static func nearest_fire(tiles: Array[Vector2i], at: Vector2, except: int = -1) -> int:
	var best: int = -1
	var best_distance: float = SpatialRules.RANGE_PX * SpatialRules.RANGE_PX
	for i: int in tiles.size():
		if i == except:
			continue
		var distance: float = at.distance_squared_to(WorldState.tile_center(tiles[i]))
		if distance < best_distance:
			best_distance = distance
			best = i
	return best
