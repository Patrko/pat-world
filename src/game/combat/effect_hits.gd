class_name EffectHits
extends RefCounted
## The status effect (StatusEffects) that did the damage of the hit events GameServer sends
## right now; &"" = a real hit. GameServer sends each event first as `event` and then as its
## own signal, which does not carry the effect: WastesFx notes it from the first, the views of
## the second ask here. So a burn tick shows a small tinted number and no hurt pose, spark or
## shake. View only.

const HITS: Array[StringName] = [&"player_hit", &"enemy_hit", &"animal_hit"]
const COLORS: Dictionary[StringName, Color] = {
	StatusEffects.BURNING: Color("ffa62b"),
	StatusEffects.POISONED: Color("8fe05a"),
	StatusEffects.FROZEN: Color("6fd0ff"),
	StatusEffects.STUNNED: Color("ffd23f"),
	StatusEffects.WET: Color("6fa0ff"),
}

static var now: StringName = &""


static func note(e: GameEvent) -> void:
	now = SerialUtil.to_string_name(e.data.get("effect")) if e.type in HITS else &""


static func is_tick() -> bool:
	return not now.is_empty()


## The colour of the number of the hit that is sent now, `normal` for a real one.
static func number_color(normal: Color) -> Color:
	return COLORS.get(now, normal)
