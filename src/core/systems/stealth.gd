class_name Stealth
extends RefCounted
## Invisible players (BuffDef.invisible: the invisibility potion). Enemies neither notice nor
## go on chasing one (EnemyAI.nearest_player, EnemyAISystem._target ask here); bosses still see
## it, and a swing that is already on its way still lands. The first attack ends it. Static.


## True when an enemy of kind `def` cannot see `player`. Pure.
static func is_hidden_from(player: PlayerState, def: EnemyDef) -> bool:
	return not player.buffs.is_empty() and not sees_hidden(def) and is_invisible(player)


## True for enemies that see invisible players too: the bosses.
static func sees_hidden(def: EnemyDef) -> bool:
	return def != null and def.lair_boss


static func is_invisible(player: PlayerState) -> bool:
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null and def.invisible:
			return true
	return false


## Ends the invisibility of `player` (it attacks): `buff_ended` {buff}. Changes state.
static func reveal(player: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for id: StringName in player.buffs.keys():
		var def: BuffDef = ContentDB.buff(id)
		if def != null and def.invisible:
			player.buffs.erase(id)
			events.append(GameEvent.new(&"buff_ended", {"buff": id}, player.id))
	return events
