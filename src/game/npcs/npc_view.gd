class_name NpcView
extends InterpolatedBody
## One NPC entity (EntityState kind npc) on the map (task 19b): an InterpolatedBody
## (smooth whole-pixel motion between ticks, one tick behind the newest state, as
## EnemyView) whose `Visual` is an AnimatedCharacter with the NpcDef's sheet over a
## DropShadow (task 23c, fades with it), plus its
## quest bubble (NpcBubble) and name label (NpcNameLabel). NpcsView creates it, feeds it
## every tick (push_state, set_bubble, set_dialogue) and every frame (set_label_wanted,
## set_talking). The node origin is the feet (the y-sort point). View only.
##
## - Walk / idle: walks (the sheet's walk loop) while the pushed step it draws has
##   length, at CharacterMotion.walk_speed_scale of that step; idles otherwise. Idle is
##   the sheet's 2-frame breathing at NpcRules.IDLE_FPS, its phase desynced per NPC
##   (NpcRules.phase_of); a sheet with one idle frame bobs 1 px instead.
## - Facing: the state's facing of the drawn tick (from its motion); in a dialogue with
##   the player it faces the player's drawn position (NpcSystem.facing_toward, the rule
##   the simulation uses, so they agree).
## - Talk: while `talking`, the sheet's `talk` frames loop (TALK_FRAME_SECONDS each);
##   without talk frames the head nods 1 px at that rate.
## - Bubble above the head (hidden while in the dialogue or a ghost), bobbing 1 px; the
##   name label above the head, or above the bubble when one shows, fading in / out.
## - arrive(): dust puff and a fade-in (the wandering trader). leave(): the view has
##   become a ghost (its entity is gone): dust puff, fade-out, then it frees itself.
## - come_out() / go_inside() (SPEC 11.8): the same without dust, with a step of
##   DOOR_STEP_PX down from its door or up to it.
## - speech_anchor(): where the tail of a speech or emote bubble ends; while it is
##   `speaking` (PeopleBubbles) the name label is off.

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const TALK_ACTION: StringName = &"talk"
const IDLE_ACTION: StringName = &"idle"
const DUST_FX: StringName = &"dust_puff"
## Dust puffs (the small ground puff strip) either side of the feet.
const DUST_OFFSETS: Array[Vector2] = [Vector2(-4, -3), Vector2(4, -3)]
## Baseline of the bubble glyph above the top art pixel: its outline ends 1 px clear of
## the head (2 px on the bob's up beat).
const BUBBLE_ABOVE_HEAD_PX: int = 2
## Label baseline above the head without a bubble: room for descenders and the outline.
const LABEL_ABOVE_HEAD_PX: int = 4
## Label baseline above the bubble's baseline: the glyph, both outlines, the bob, a 1 px
## gap and the label's descenders.
const LABEL_ABOVE_BUBBLE_PX: int = 13
const DOOR_STEP_PX: int = 8

var entity_id: int = 0
var def_id: StringName = &""
## Ground shadow (task 23c), drawn under `visual` (not moved by its bob or nod) and
## fading with it (trader arrive / leave).
var shadow: DropShadow = null
var visual: AnimatedCharacter = null
var bubble: NpcBubble = null
var label: NpcNameLabel = null
## Where dust puffs go (null = the parent).
var fx_parent: Node = null
var speaking: bool = false

var _phase: float = 0.0
var _time: float = 0.0
var _bubble_kind: StringName = NpcRules.BUBBLE_NONE
var _in_dialogue: bool = false
var _face_point: Vector2 = Vector2.ZERO
var _talking: bool = false
var _label_wanted: bool = false
var _label_alpha: float = 0.0
var _arriving: bool = false
var _leaving: bool = false
var _fade_elapsed: float = 0.0
## Height of the step between the door and its place while it comes out or goes in.
var _door_step: int = 0
## Per pushed tick (aligned): tick, facing.
var _hist_ticks: PackedInt32Array = PackedInt32Array()
var _hist_facing: Array[Vector2i] = []


func _init() -> void:
	name = "Npc"
	shadow = DropShadow.create(DropShadow.CHARACTER_SIZE)
	add_child(shadow)
	visual = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	visual.name = "Visual"
	add_child(visual)
	visual.action_finished.connect(_on_action_finished)
	bubble = NpcBubble.new()
	add_child(bubble)
	label = NpcNameLabel.new()
	add_child(label)


## Shows `entity` (its NpcDef's sheet and name) at tick `tick`. False when the sheet is
## missing.
func setup(entity: EntityState, tick: int) -> bool:
	entity_id = entity.id
	def_id = entity.def_id
	name = "Npc%d" % entity.id
	var def: NpcDef = Npcs.def_of(entity)
	var sheet: StringName = entity.def_id
	if def != null:
		if not def.sheet.is_empty():
			sheet = def.sheet
		label.set_text(def.display_name)
	var ok: bool = visual.setup(sheet)
	visual.idle_fps = NpcRules.IDLE_FPS
	_phase = NpcRules.phase_of(entity.id)
	visual.set_loop_phase(_phase * float(maxi(visual.action_frame_count(IDLE_ACTION), 1)))
	push_state(entity, tick)
	_layout()
	return ok


## The authoritative state of `entity` at tick `tick` (once per tick).
func push_state(entity: EntityState, tick: int) -> void:
	push_position(entity.position, tick)
	if not _hist_ticks.is_empty() and _hist_ticks[_hist_ticks.size() - 1] == tick:
		_hist_facing[_hist_facing.size() - 1] = entity.facing
	else:
		_hist_ticks.append(tick)
		_hist_facing.append(entity.facing)
		if _hist_ticks.size() > HISTORY_SIZE:
			_hist_ticks.remove_at(0)
			_hist_facing.remove_at(0)


## Bubble for this tick (NpcRules.BUBBLE_*).
func set_bubble(kind: StringName) -> void:
	_bubble_kind = kind


func bubble_kind() -> StringName:
	return _bubble_kind


## In a dialogue with the player standing at `player_position` (feet), or not.
func set_dialogue(in_dialogue: bool, player_position: Vector2 = Vector2.ZERO) -> void:
	_in_dialogue = in_dialogue
	_face_point = player_position


func in_dialogue() -> bool:
	return _in_dialogue


## Runs (true) or ends (false) the talk loop.
func set_talking(talking: bool) -> void:
	if talking == _talking:
		return
	_talking = talking
	if talking:
		_start_talk()
	elif visual.get_action() == TALK_ACTION:
		visual.stop_action()


func is_talking() -> bool:
	return _talking


## Whether the name label should show (the player is near); it fades toward it.
func set_label_wanted(wanted: bool) -> void:
	_label_wanted = wanted


func label_wanted() -> bool:
	return _label_wanted


func label_alpha() -> float:
	return _label_alpha


## Trader arrival: a dust puff and a fade-in.
func arrive() -> void:
	if _leaving:
		return
	_arriving = true
	_fade_elapsed = 0.0
	visual.set_faded(0.0)
	shadow.follow_alpha(0.0)
	_puff()


## Trader departure: the entity is gone; puff, fade out, then free.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	_arriving = false
	_fade_elapsed = 0.0
	set_talking(false)
	_label_wanted = false
	_puff()


## Came out of its house: fades in while it steps `step` px down from the door.
func come_out(step: int) -> void:
	if _leaving:
		return
	_arriving = true
	_fade_elapsed = 0.0
	_door_step = step
	visual.set_faded(0.0)
	shadow.follow_alpha(0.0)


## Went into its house: the entity is gone; a step to the door, fade out, then free.
func go_inside() -> void:
	if _leaving:
		return
	_leaving = true
	_arriving = false
	_fade_elapsed = 0.0
	_door_step = DOOR_STEP_PX
	set_talking(false)
	_label_wanted = false


## Feet-relative point right above the head and the quest bubble.
func speech_anchor() -> Vector2:
	return Vector2(0, label_baseline(-visual.art_height(), bubble.visible) + 1)


func is_arriving() -> bool:
	return _arriving


func is_leaving() -> bool:
	return _leaving


func _process(delta: float) -> void:
	super(delta)
	update_visual(delta)


## One frame of the visual (after the position moved).
func update_visual(delta: float) -> void:
	_time += delta
	if _leaving:
		_fade_elapsed += delta
		visual.set_faded(NpcRules.leave_alpha(_fade_elapsed))
		if _fade_elapsed >= NpcRules.LEAVE_FADE_SECONDS:
			queue_free()
	elif _arriving:
		_fade_elapsed += delta
		visual.set_faded(NpcRules.arrive_alpha(_fade_elapsed))
		if _fade_elapsed >= NpcRules.ARRIVE_FADE_SECONDS:
			_arriving = false
	shadow.follow_alpha(visual.modulate.a)
	var segment: PackedVector2Array = drawn_segment()
	var moving: bool = CharacterMotion.is_moving(segment[0], segment[1])
	if _in_dialogue and not _leaving:
		visual.set_facing(NpcSystem.facing_toward(_face_point - position, visual.get_facing()))
	else:
		var index: int = _hist_ticks.find(drawn_tick())
		if index >= 0:
			visual.set_facing(_hist_facing[index])
	visual.set_moving(moving, CharacterMotion.walk_speed_scale(segment[0], segment[1]))
	visual.position = Vector2(0, _body_bob(moving) - _step_up())
	shadow.position.y = -_step_up()
	_label_alpha = NpcRules.fade_toward(_label_alpha, _label_wanted and not _leaving and not speaking, delta,
			NpcRules.LABEL_FADE_SECONDS)
	_layout()


## Whole pixels towards the door while it comes out or goes in, else 0.
func _step_up() -> int:
	if _door_step == 0 or not (_arriving or _leaving):
		return 0
	var there: float = _fade_elapsed / NpcRules.LEAVE_FADE_SECONDS if _leaving \
			else 1.0 - _fade_elapsed / NpcRules.ARRIVE_FADE_SECONDS
	return roundi(clampf(there, 0.0, 1.0) * _door_step)


## Vertical whole-pixel offset of the body: the 1 px nod while talking without talk
## frames, the 1 px idle bob on a sheet with one idle frame, else 0.
func _body_bob(moving: bool) -> int:
	if _talking and not visual.has_action(TALK_ACTION):
		return NpcRules.bob_offset(_time, 2.0 * NpcRules.TALK_FRAME_SECONDS, 0.0)
	if not moving and not _talking and visual.action_frame_count(IDLE_ACTION) < 2:
		return NpcRules.bob_offset(_time, NpcRules.IDLE_BOB_PERIOD_SECONDS, _phase)
	return 0


## Places the bubble above the head and the label above it (or the head).
func _layout() -> void:
	var head_top: int = -visual.art_height()
	var shown: StringName = _bubble_kind if not _in_dialogue and not _leaving else NpcRules.BUBBLE_NONE
	bubble.show_kind(shown, Vector2(0, head_top - BUBBLE_ABOVE_HEAD_PX),
			NpcRules.bob_offset(_time, NpcRules.BUBBLE_BOB_PERIOD_SECONDS, _phase))
	label.set_baseline(Vector2(0, label_baseline(head_top, bubble.visible)))
	label.set_alpha(_label_alpha)


## Label baseline (feet-relative y) for the top art row `head_top`, above the bubble
## when one shows.
static func label_baseline(head_top: int, bubble_shown: bool) -> int:
	if bubble_shown:
		return head_top - BUBBLE_ABOVE_HEAD_PX - LABEL_ABOVE_BUBBLE_PX
	return head_top - LABEL_ABOVE_HEAD_PX


func _start_talk() -> void:
	if not visual.has_action(TALK_ACTION):
		return
	var frames: int = maxi(visual.action_frame_count(TALK_ACTION), 1)
	visual.play_action(TALK_ACTION, NpcRules.TALK_FRAME_SECONDS * float(frames))


## Loops the talk action: restarted in the same frame it ends (no idle frame between).
func _on_action_finished(action: StringName) -> void:
	if action == TALK_ACTION and _talking and visual.get_action() == &"":
		_start_talk()


func _puff() -> void:
	var parent: Node = fx_parent if fx_parent != null else get_parent()
	if parent != null:
		for offset: Vector2 in DUST_OFFSETS:
			FxStrip.spawn(parent, DUST_FX, position + offset)
