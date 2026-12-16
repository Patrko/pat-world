extends TestCase
## Task 19b: NpcsView / NpcView / NpcRules — view sync per NPC entity, quest bubble
## rule, name label distance and fade, talk loop, idle desync, trader arrival and ghost.

const FRAME: float = 1.0 / 60.0

var f: NpcFixture
var view: NpcsView


func before_each() -> void:
	f = NpcFixture.new()
	view = NpcsView.new()


func after_each() -> void:
	view.free()


func _step_tick() -> void:
	f.state.tick += 1


func _frames(npc_view: NpcView, seconds: float) -> void:
	var n: int = int(ceilf(seconds / FRAME))
	for i: int in n:
		npc_view.update_visual(FRAME)


# --- sync ---

func test_one_view_per_npc_entity_created_and_removed_with_the_state() -> void:
	GroundItems.spawn(f.state, &"wood", 1, Vector2(60, 60))
	Enemies.spawn(f.state, &"slime", Vector2(300, 300))
	view.sync(f.state)
	assert_eq(view.count(), 3, "hermit, smith, farmer; no trader yet; items and enemies ignored")
	var hermit: EntityState = f.npc(&"hermit")
	var hermit_view: NpcView = view.view_of(hermit.id)
	if not assert_not_null(hermit_view):
		return
	assert_eq(hermit_view.visual.sheet_id, &"hermit")
	assert_eq(hermit_view.label.text, "Hermit")
	assert_eq(hermit_view.position, InterpolatedBody.pixel_round(hermit.position), "at the feet")
	view.sync(f.state)
	assert_eq(view.count(), 3, "same tick: nothing changes")
	# The smith's body goes away (any reason but trader_left): removed at once.
	var smith_view: NpcView = view.view_of(f.npc(&"smith").id)
	Npcs.despawn(f.state, &"smith")
	_step_tick()
	view.sync(f.state)
	assert_eq(view.count(), 2)
	assert_true(smith_view.is_queued_for_deletion(), "removed at once")
	# The trader appears: a new view with its own sheet.
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(20, 20))
	_step_tick()
	view.sync(f.state)
	assert_eq(view.count(), 3)
	var trader_view: NpcView = view.view_of(trader.id)
	if assert_not_null(trader_view):
		assert_eq(trader_view.visual.sheet_id, &"trader")
		assert_false(trader_view.is_arriving(), "no arrival effect without trader_arrived")


func test_walks_while_moving_and_idles_facing_the_state() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	hermit.facing = Vector2i.LEFT
	view.sync(f.state)
	var v: NpcView = view.view_of(hermit.id)
	v.update_visual(0.0)
	assert_eq(v.visual.current_animation(), &"idle_left")
	hermit.position += Vector2(0.5, 0)
	hermit.facing = Vector2i.RIGHT
	_step_tick()
	view.sync(f.state)
	v._advance(0.025, Engine.get_process_frames() + 1)
	v.update_visual(0.0)
	assert_eq(v.visual.current_animation(), &"walk_right")
	assert_almost_eq(v.visual._speed_scale, CharacterMotion.MIN_WALK_SCALE, 0.001, "slow stroll")


func test_idle_breathing_is_slow_and_desynced_per_npc() -> void:
	view.sync(f.state)
	var hermit_view: NpcView = view.view_of(f.npc(&"hermit").id)
	var smith_view: NpcView = view.view_of(f.npc(&"smith").id)
	assert_almost_eq(hermit_view.visual.idle_fps, NpcRules.IDLE_FPS, 0.0001)
	assert_ne(NpcRules.phase_of(hermit_view.entity_id), NpcRules.phase_of(smith_view.entity_id))
	var a: float = NpcRules.phase_of(hermit_view.entity_id) * 2.0
	assert_eq(hermit_view.visual.current_frame(), int(a), "idle starts at its own phase")
	for id: int in [1, 2, 3, 4, 50]:
		var p: float = NpcRules.phase_of(id)
		assert_true(p >= 0.0 and p < 1.0, "phase in [0, 1)")


# --- bubble ---

func test_bubble_offer_turn_in_none_and_hidden_in_dialogue() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	assert_eq(NpcRules.bubble_for(f.state, 1, hermit), NpcRules.BUBBLE_OFFER, "firewood is available")
	assert_eq(NpcRules.bubble_text(NpcRules.BUBBLE_OFFER), "!")
	Quests.start(f.state, 1, &"hermit_firewood")
	assert_eq(NpcRules.bubble_for(f.state, 1, hermit), NpcRules.BUBBLE_NONE, "active, not ready, nothing else to offer")
	f.player.inventory.add(&"wood", 10)
	Quests.refresh(f.state, f.player)
	assert_eq(NpcRules.bubble_for(f.state, 1, hermit), NpcRules.BUBBLE_TURN_IN, "ready to turn in")
	assert_eq(NpcRules.bubble_text(NpcRules.BUBBLE_TURN_IN), "?")
	f.player.inventory.remove(&"wood", 10)
	Quests.refresh(f.state, f.player)
	assert_eq(NpcRules.bubble_for(f.state, 1, hermit), NpcRules.BUBBLE_NONE, "items dropped: not ready")
	f.player.inventory.add(&"wood", 10)
	Quests.refresh(f.state, f.player)
	# The view shows it, and hides it while the player talks to this NPC.
	view.sync(f.state)
	var v: NpcView = view.view_of(hermit.id)
	v.update_visual(0.0)
	assert_eq(v.bubble_kind(), NpcRules.BUBBLE_TURN_IN)
	assert_true(v.bubble.visible)
	f.player.dialogue_npc = hermit.id
	assert_eq(NpcRules.bubble_for(f.state, 1, hermit), NpcRules.BUBBLE_NONE, "in dialogue")
	_step_tick()
	view.sync(f.state)
	v.update_visual(0.0)
	assert_false(v.bubble.visible, "hidden during the dialogue")
	# A trader has no quests; an unknown player sees no bubble.
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(20, 20))
	assert_eq(NpcRules.bubble_for(f.state, 1, trader), NpcRules.BUBBLE_NONE, "trader: no quests")
	assert_eq(NpcRules.bubble_for(f.state, 2, f.npc(&"smith")), NpcRules.BUBBLE_NONE, "unknown player")


func test_bubble_turn_in_wins_over_offer_and_bobs_one_pixel() -> void:
	var kinds: Array[Dictionary] = [{"type": &"start_quest", "quest": &"a"}, {"type": &"turn_in_quest", "quest": &"b"}]
	assert_eq(NpcRules.quest_action_kind(kinds), NpcRules.BUBBLE_TURN_IN)
	assert_eq(NpcRules.quest_action_kind([{"type": &"end"}] as Array[Dictionary]), NpcRules.BUBBLE_NONE)
	var seen: Dictionary = {}
	for i: int in 40:
		seen[NpcRules.bob_offset(float(i) * 0.05, NpcRules.BUBBLE_BOB_PERIOD_SECONDS, 0.3)] = true
	assert_eq(seen.keys().size(), 2, "two positions")
	assert_true(seen.has(0) and seen.has(-1), "0 and 1 px up")


# --- name label ---

func test_label_shows_within_three_tiles_with_hysteresis() -> void:
	assert_true(NpcRules.label_wanted(3.0 * 16.0, false), "3 tiles: shows")
	assert_false(NpcRules.label_wanted(3.0 * 16.0 + 1.0, false), "beyond: not yet")
	assert_true(NpcRules.label_wanted(3.0 * 16.0 + 4.0, true), "kept while just beyond")
	assert_false(NpcRules.label_wanted(3.5 * 16.0 + 1.0, true), "hidden past 3.5 tiles")
	assert_almost_eq(NpcRules.fade_toward(0.0, true, 0.1, 0.2), 0.5, 0.0001)
	assert_almost_eq(NpcRules.fade_toward(0.9, true, 0.1, 0.2), 1.0, 0.0001, "clamped")
	assert_almost_eq(NpcRules.fade_toward(0.2, false, 0.1, 0.2), 0.0, 0.0001, "clamped")


func test_label_fades_in_near_the_player_and_out_far_away() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	view.sync(f.state)
	var v: NpcView = view.view_of(hermit.id)
	# The fixture player stands one tile south of the hermit.
	view.update_views(f.state, FRAME, f.player.position)
	assert_true(v.label_wanted())
	v.update_visual(0.1)
	assert_almost_eq(v.label_alpha(), 0.5, 0.0001, "half way after 0.1 s")
	assert_true(v.label.visible)
	_frames(v, NpcRules.LABEL_FADE_SECONDS)
	assert_almost_eq(v.label_alpha(), 1.0, 0.0001)
	assert_almost_eq(v.label.modulate.a, 1.0, 0.0001)
	var smith_view: NpcView = view.view_of(f.npc(&"smith").id)
	assert_false(smith_view.label_wanted(), "the smith is far away")
	var far: Vector2 = NpcFixture.feet(Vector2i(24, 24))
	view.update_views(f.state, FRAME, far)
	assert_false(v.label_wanted())
	_frames(v, NpcRules.LABEL_FADE_SECONDS + FRAME)
	assert_almost_eq(v.label_alpha(), 0.0, 0.0001)
	assert_false(v.label.visible, "hidden when faded out")


func test_label_sits_above_the_bubble_when_one_shows() -> void:
	view.sync(f.state)
	var v: NpcView = view.view_of(f.npc(&"hermit").id)
	v.update_visual(0.0)
	assert_true(v.bubble.visible, "firewood offer")
	var with_bubble: float = v.label.position.y
	f.player.dialogue_npc = v.entity_id
	_step_tick()
	view.sync(f.state)
	v.update_visual(0.0)
	var head_top: int = -v.visual.art_height()
	assert_eq(with_bubble, float(NpcView.label_baseline(head_top, true)))
	assert_eq(v.label.position.y, float(NpcView.label_baseline(head_top, false)), "drops onto the head without the bubble")
	assert_true(NpcView.label_baseline(head_top, true) + 2 + 1 < head_top - NpcView.BUBBLE_ABOVE_HEAD_PX \
			- NpcBubble.glyph_ascent() - 1 - 1, "descenders and outline clear the bubble on its up beat")
	assert_eq(v.label.position, v.label.position.round(), "whole pixels")
	assert_eq(v.bubble.position, v.bubble.position.round(), "whole pixels")


# --- talk ---

func test_talks_while_the_dialogue_text_reveals_and_faces_the_player() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	hermit.facing = Vector2i.LEFT
	f.player.dialogue_npc = hermit.id
	var revealing: Array[bool] = [true]
	view.reveal_probe = func() -> bool: return revealing[0]
	view.sync(f.state)
	var v: NpcView = view.view_of(hermit.id)
	view.update_views(f.state, FRAME, f.player.position)
	v.update_visual(0.0)
	assert_true(v.is_talking())
	assert_eq(v.visual.get_action(), &"talk")
	assert_eq(v.visual.get_facing(), Vector2i.DOWN, "faces the player one tile south")
	assert_eq(v.visual.current_animation(), &"talk_down")
	# The loop keeps going across its end (no idle frame in between).
	for i: int in 60:
		v.visual._advance(FRAME, Engine.get_process_frames())
		assert_eq(v.visual.get_action(), &"talk", "still talking at frame %d" % i)
	revealing[0] = false
	view.update_views(f.state, FRAME, f.player.position)
	assert_false(v.is_talking(), "text revealed: listens")
	assert_eq(v.visual.get_action(), &"")
	# Unknown reveal state: talks for as long as the dialogue is open.
	view.reveal_probe = Callable()
	view.update_views(f.state, FRAME, f.player.position)
	assert_true(v.is_talking())
	f.player.dialogue_npc = 0
	_step_tick()
	view.update_views(f.state, FRAME, f.player.position)
	assert_false(v.is_talking(), "dialogue closed")
	assert_true(NpcRules.talk_wanted(true, false, false))
	assert_false(NpcRules.talk_wanted(false, false, true))


# --- trader ---

func test_trader_arrives_with_a_fade_in() -> void:
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(20, 20))
	view.on_trader_arrived(trader.id, Vector2i(20, 20))
	view.sync(f.state)
	var v: NpcView = view.view_of(trader.id)
	if not assert_not_null(v):
		return
	assert_true(v.is_arriving())
	assert_almost_eq(v.visual.modulate.a, 0.0, 0.0001, "starts invisible")
	assert_true(_has_fx(view), "dust puff")
	_frames(v, NpcRules.ARRIVE_FADE_SECONDS * 0.5)
	assert_true(v.visual.modulate.a > 0.3 and v.visual.modulate.a < 0.7, "half faded in")
	_frames(v, NpcRules.ARRIVE_FADE_SECONDS)
	assert_false(v.is_arriving())
	assert_almost_eq(v.visual.modulate.a, 1.0, 0.0001)


func test_trader_ghost_fades_out_after_leaving_then_frees_itself() -> void:
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(20, 20))
	view.sync(f.state)
	var v: NpcView = view.view_of(trader.id)
	# trader_left comes after the step that removed the body, before the next sync.
	Npcs.despawn(f.state, Npcs.TRADER)
	view.on_trader_left(trader.id)
	assert_eq(view.count(), 3, "the ghost is no longer listed")
	assert_null(view.view_of(trader.id))
	assert_true(v.is_leaving())
	_step_tick()
	view.sync(f.state)
	assert_false(v.is_queued_for_deletion(), "kept for the fade")
	v.update_visual(0.0)
	assert_false(v.bubble.visible)
	assert_false(v.label.visible)
	_frames(v, NpcRules.LEAVE_FADE_SECONDS * 0.5)
	assert_false(v.is_queued_for_deletion(), "still fading")
	assert_true(v.visual.modulate.a > 0.3 and v.visual.modulate.a < 0.7, "half faded out")
	_frames(v, NpcRules.LEAVE_FADE_SECONDS * 0.5 + FRAME)
	assert_true(v.is_queued_for_deletion(), "freed once faded out")
	assert_almost_eq(NpcRules.leave_alpha(NpcRules.LEAVE_FADE_SECONDS), 0.0, 0.0001)
	# A trader_left for an unknown id does nothing.
	view.on_trader_left(9999)
	assert_eq(view.count(), 3)


func _has_fx(root: Node) -> bool:
	for child: Node in root.get_children():
		if child is FxStrip:
			return true
	return false
