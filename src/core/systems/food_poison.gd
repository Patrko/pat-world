class_name FoodPoison
extends RefCounted
## What eating something poisonous does (ItemDef.poison_ticks, the raw pufferfish). The one
## place for it: when there is a "poisoned" status effect, start it here instead.

## HP lost at once for every POISON_STEP_TICKS ticks of poison.
const POISON_STEP_TICKS: int = 20


## Poisons `player`: it loses HP (never the last one) and `player_poisoned` {ticks, damage}
## is emitted. Changes state.
static func apply(_state: GameState, player: PlayerState, ticks: int) -> Array[GameEvent]:
	@warning_ignore("integer_division")
	var damage: int = mini(maxi(ticks / POISON_STEP_TICKS, 1), player.hp - 1)
	player.hp -= maxi(damage, 0)
	return [GameEvent.new(&"player_poisoned", {"ticks": ticks, "damage": maxi(damage, 0)}, player.id)]
