class_name FootstepRules
extends RefCounted
## Footstep decisions (SPEC 10.1): which sound the ground makes, and on which frames of
## the walk animation a foot comes down. Pure. Grounds are looked up by Terrain.name_of()
## name, so an id that does not exist yet is never needed.

const SNOW: StringName = &"snow"
## Terrain name -> effect. Unknown ground sounds like grass.
const GROUND: Dictionary[StringName, StringName] = {
	&"water_deep": SoundBank.STEP_SAND,
	&"water_shallow": SoundBank.STEP_SAND,
	&"sand": SoundBank.STEP_SAND,
	&"grass": SoundBank.STEP_GRASS,
	&"forest": SoundBank.STEP_GRASS,
	&"dirt": SoundBank.STEP_SAND,
	&"rocky": SoundBank.STEP_STONE,
	&"tilled_dry": SoundBank.STEP_SAND,
	&"tilled_wet": SoundBank.STEP_SAND,
	SNOW: SoundBank.STEP_SNOW,
	&"ash": SoundBank.STEP_SAND,
	&"basalt": SoundBank.STEP_STONE,
	&"lava": SoundBank.STEP_STONE,
}


## The footstep on a tile: a placed floor covers whatever terrain is under it.
static func effect_for(terrain_name: StringName, floor_id: StringName) -> StringName:
	if not floor_id.is_empty():
		return SoundBank.STEP_WOOD
	return GROUND.get(terrain_name, SoundBank.STEP_GRASS)


static func is_snow(terrain_name: StringName) -> bool:
	return terrain_name == SNOW


## True when a foot lands as the walk loop goes from `previous` to `frame` (-1 = not
## walking). The sheets lift a foot on frames 0 and 2 and have both feet down on 1 and 3
## (tools/art/characters.gd), so every other frame is a step: four a second walking,
## 1.6 times as many sprinting.
static func lands(previous: int, frame: int) -> bool:
	return frame != previous and frame >= 0 and frame % 2 == 1
