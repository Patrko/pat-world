class_name NpcBond
extends RefCounted
## What is between one player and one NPC (SPEC 11.8): friendship, the gift of the day, the
## job taken, and what the NPC lately said. Kept in PlayerState.bonds by NPC id; made on
## the first talk or remark (Friendship.bond_of). Rules: Friendship, Jobs, Barks.

## Friendship points, 0..Friendship.MAX_POINTS (hearts: Friendship.hearts_for).
var friendship: int = 0
## The player has talked to this NPC, so it knows the player.
var met: bool = false
## ClockState.day of the last gift; 0 = never.
var gift_day: int = 0
## Friendship points earned by trading on day `trade_day`.
var trade_day: int = 0
var trade_points: int = 0
## The highest hearts a present was given for (NpcDef.presents); 0 = none yet.
var presents: int = 0
## The hearts of the present handed over in the talk that is open (its words are shown
## until the player answers); 0 = none.
var present_now: int = 0
## JobDef id of the job taken and not handed in; &"" = none.
var job_id: StringName = &""
## ClockState.day a job was last taken; 0 = never.
var job_day: int = 0
## Progress of the job, 0..its count.
var job_progress: int = 0
## JobDef id of the job last handed in (its thanks are shown); &"" = none.
var job_done: StringName = &""
## GameState.tick the NPC last waved at the player; -1 = never.
var wave_tick: int = -1
## The player is near (Barks: coming near is what makes an NPC speak up).
var near: bool = false
## The last remarks (bark ids, oldest first), so they do not repeat at once.
var recent_barks: Array[StringName] = []


func to_dict() -> Dictionary:
	var barks_out: Array = []
	for bark_id: StringName in recent_barks:
		barks_out.append(String(bark_id))
	return {
		"friendship": friendship,
		"met": met,
		"gift_day": gift_day,
		"trade_day": trade_day,
		"trade_points": trade_points,
		"presents": presents,
		"present_now": present_now,
		"job_id": String(job_id),
		"job_day": job_day,
		"job_progress": job_progress,
		"job_done": String(job_done),
		"wave_tick": wave_tick,
		"near": near,
		"recent_barks": barks_out,
	}


static func from_dict(d: Dictionary) -> NpcBond:
	var b: NpcBond = NpcBond.new()
	b.friendship = clampi(SerialUtil.to_int(d.get("friendship"), 0), 0, Friendship.MAX_POINTS)
	b.met = SerialUtil.to_bool(d.get("met"), false)
	b.gift_day = maxi(SerialUtil.to_int(d.get("gift_day"), 0), 0)
	b.trade_day = maxi(SerialUtil.to_int(d.get("trade_day"), 0), 0)
	b.trade_points = maxi(SerialUtil.to_int(d.get("trade_points"), 0), 0)
	b.presents = clampi(SerialUtil.to_int(d.get("presents"), 0), 0, Friendship.MAX_HEARTS)
	b.present_now = clampi(SerialUtil.to_int(d.get("present_now"), 0), 0, Friendship.MAX_HEARTS)
	b.job_id = SerialUtil.to_string_name(d.get("job_id"))
	b.job_day = maxi(SerialUtil.to_int(d.get("job_day"), 0), 0)
	b.job_progress = maxi(SerialUtil.to_int(d.get("job_progress"), 0), 0)
	b.job_done = SerialUtil.to_string_name(d.get("job_done"))
	b.wave_tick = maxi(SerialUtil.to_int(d.get("wave_tick"), -1), -1)
	b.near = SerialUtil.to_bool(d.get("near"), false)
	for value: Variant in SerialUtil.to_array(d.get("recent_barks")):
		var bark_id: StringName = SerialUtil.to_string_name(value)
		if not bark_id.is_empty() and b.recent_barks.size() < Barks.REMEMBERED:
			b.recent_barks.append(bark_id)
	return b
