class_name StructureVerbs
extends RefCounted
## The word after [E] for the pieces whose use depends on more than their kind (SPEC 11.5):
## a beehive only when there is honey, a teleporter with a hammer in hand. HudModel has the
## verbs of the rest. Static and pure.

const VERB_COLOUR: String = "Change colour"
const VERB_WAIT: String = "Recharging"
const VERB_ALONE: String = "Needs a partner"


## `verb` (HudModel.interaction_verb()) as it holds now for `player` at `target`
## (Interaction.target()); "" = no prompt.
static func for_state(verb: String, state: GameState, player: PlayerState, target: Dictionary) -> String:
	if verb.is_empty() or SerialUtil.to_string_name(target.get("kind")) != Interaction.KIND_STRUCTURE:
		return verb
	var tile: Vector2i = target["tile"]
	var def: StructureDef = state.world.structure_def_at(tile)
	if def == null:
		return verb
	match def.interact:
		StructureDef.INTERACT_COLLECT:
			var stock: int = state.world.structure_int(tile, WorldState.KEY_STOCK)
			if stock < 1:
				return ""
			return "%s %s" % [verb, ItemInfo.name_of(def.work_item).to_lower()]
		StructureDef.INTERACT_TELEPORTER:
			if Building.holds_hammer(player):
				return VERB_COLOUR
			if Teleporters.partner_of(state.world, tile) == Structures.NOWHERE:
				return VERB_ALONE
			if player.teleport_cooldown_ticks > 0:
				return VERB_WAIT
	return verb
