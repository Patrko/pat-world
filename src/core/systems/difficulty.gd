class_name Difficulty
extends RefCounted
## How hard a world is (SPEC 11.7). Static and pure. The id is WorldEvents.difficulty, chosen
## for a new world and changed by SetDifficultyCommand.
##
## - peaceful: no enemies come by themselves, no blood moon, no elites, and nothing that falls
##   from the sky hurts. The lair bosses stay in their lairs and hit softer. Quests that ask
##   for other enemies are done at once, and no job asks for them.
## - normal: the plain rules.
## - hard, crazy: more and stronger enemies, more elites, sooner blood moons, more XP.

const PEACEFUL: StringName = &"peaceful"
const NORMAL: StringName = &"normal"
const HARD: StringName = &"hard"
const CRAZY: StringName = &"crazy"
## From easy to hard (menus).
const IDS: Array[StringName] = [PEACEFUL, NORMAL, HARD, CRAZY]

const _TITLES: Dictionary[StringName, String] = {
	PEACEFUL: "Peaceful", NORMAL: "Normal", HARD: "Hard", CRAZY: "Crazy",
}
const _TEXTS: Dictionary[StringName, String] = {
	PEACEFUL: "No enemies come by themselves",
	NORMAL: "For a first world",
	HARD: "More and stronger enemies, +25 % XP",
	CRAZY: "Blood moon every 4 nights, +50 % XP",
}
const _CAP: Dictionary[StringName, float] = {PEACEFUL: 0.0, NORMAL: 1.0, HARD: 1.25, CRAZY: 1.5}
const _DAMAGE: Dictionary[StringName, float] = {PEACEFUL: 0.75, NORMAL: 1.0, HARD: 1.25, CRAZY: 1.5}
const _HP: Dictionary[StringName, float] = {PEACEFUL: 1.0, NORMAL: 1.0, HARD: 1.25, CRAZY: 1.5}
const _ELITES: Dictionary[StringName, float] = {PEACEFUL: 0.0, NORMAL: 1.0, HARD: 1.5, CRAZY: 2.0}
const _XP: Dictionary[StringName, float] = {PEACEFUL: 1.0, NORMAL: 1.0, HARD: 1.25, CRAZY: 1.5}
## Nights from one blood moon to the next: at least x, at most y.
const _MOON_NIGHTS: Dictionary[StringName, Vector2i] = {
	PEACEFUL: Vector2i(6, 9), NORMAL: Vector2i(6, 9), HARD: Vector2i(5, 8), CRAZY: Vector2i(4, 4),
}


## `id` when it is a difficulty, else NORMAL.
static func clean(id: StringName) -> StringName:
	return id if IDS.has(id) else NORMAL


static func of(state: GameState) -> StringName:
	return clean(state.world.events.difficulty)


static func is_peaceful(state: GameState) -> bool:
	return of(state) == PEACEFUL


## True when enemies of the kind `def_id` never come in this world: a quest or job that asks
## for them is as good as done (Quests.refresh, Jobs).
static func has_no(state: GameState, def_id: StringName) -> bool:
	var def: EnemyDef = ContentDB.enemy(def_id)
	return is_peaceful(state) and def != null and def.lair.is_empty()


## Name and one short line, for menus.
static func title(id: StringName) -> String:
	return _TITLES[clean(id)]


static func text(id: StringName) -> String:
	return _TEXTS[clean(id)]


## The difficulty after `id` in IDS (the first after the last).
static func next(id: StringName) -> StringName:
	return IDS[(IDS.find(clean(id)) + 1) % IDS.size()]


## `cap` enemies around a player become this many.
static func cap(state: GameState, normal: int) -> int:
	return roundi(float(normal) * _CAP[of(state)])


## Attack power `power` of an enemy.
static func power(state: GameState, normal: int) -> int:
	return maxi(1, roundi(float(normal) * _DAMAGE[of(state)]))


## Full health of a new enemy that has `normal`.
static func hp(state: GameState, normal: int) -> int:
	return maxi(1, roundi(float(normal) * _HP[of(state)]))


static func elite_factor(state: GameState) -> float:
	return _ELITES[of(state)]


## XP for something worth `normal`.
static func xp(state: GameState, normal: int) -> int:
	return roundi(float(normal) * _XP[of(state)])


static func moon_nights(state: GameState) -> Vector2i:
	return _MOON_NIGHTS[of(state)]
