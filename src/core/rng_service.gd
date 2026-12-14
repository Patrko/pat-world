class_name RngService
extends RefCounted
## The only source of randomness in the simulation.
##
## Every system draws from its own named stream: `state.rng.stream(&"spawning")`.
## A stream is seeded from (world seed, stream name) with a stable 64-bit FNV-1a hash,
## so the same world seed always gives the same sequence per stream, and drawing from
## one stream never changes another. Stream states are serialized, so a loaded game
## continues every sequence where it stopped.
## Never call randi()/randf() or create a RandomNumberGenerator anywhere else.

const _FNV_OFFSET_HI: int = 0xcbf29ce4
const _FNV_OFFSET_LO: int = 0x84222325
const _FNV_PRIME_LO: int = 0x1b3 # 64-bit prime is 2^40 + 0x1b3
const _MASK_32: int = 0xFFFFFFFF

var world_seed: int = 0
var _streams: Dictionary[StringName, RandomNumberGenerator] = {}


func _init(p_world_seed: int = 0) -> void:
	world_seed = p_world_seed


## Returns the named stream, creating it on first use. Always the same object for a
## name until the service is replaced (e.g. by loading a game).
func stream(stream_name: StringName) -> RandomNumberGenerator:
	if _streams.has(stream_name):
		return _streams[stream_name]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = stream_seed(world_seed, stream_name)
	_streams[stream_name] = rng
	return rng


## Names of the streams created so far, sorted.
func stream_names() -> Array[StringName]:
	var names: Array[StringName] = []
	names.assign(_streams.keys())
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return names


## Seed of the stream `stream_name` for a world seed.
static func stream_seed(p_world_seed: int, stream_name: StringName) -> int:
	return fnv1a64(("%d:%s" % [p_world_seed, stream_name]).to_utf8_buffer())


## 64-bit FNV-1a of `bytes`, as the signed int with the same bits.
## Computed on two 32-bit halves so no step relies on integer overflow.
static func fnv1a64(bytes: PackedByteArray) -> int:
	var hi: int = _FNV_OFFSET_HI
	var lo: int = _FNV_OFFSET_LO
	for b: int in bytes:
		lo = lo ^ b
		# (hi:lo) * (2^40 + 0x1b3) mod 2^64; the hi * 2^40 term falls off the top.
		var lo_product: int = lo * _FNV_PRIME_LO
		var new_hi: int = hi * _FNV_PRIME_LO + (lo << 8) + (lo_product >> 32)
		lo = lo_product & _MASK_32
		hi = new_hi & _MASK_32
	return SerialUtil.int64_from_halves(hi, lo)


static func fnv1a64_string(text: String) -> int:
	return fnv1a64(text.to_utf8_buffer())


func to_dict() -> Dictionary:
	var streams: Dictionary = {}
	for stream_name: StringName in stream_names():
		var rng: RandomNumberGenerator = _streams[stream_name]
		streams[String(stream_name)] = {
			"seed": SerialUtil.int64_to_hex(rng.seed),
			"state": SerialUtil.int64_to_hex(rng.state),
		}
	return {
		"world_seed": SerialUtil.int64_to_hex(world_seed),
		"streams": streams,
	}


static func from_dict(d: Dictionary) -> RngService:
	var service: RngService = RngService.new(SerialUtil.int64_from_hex(d.get("world_seed"), 0))
	var streams: Dictionary = SerialUtil.to_dict(d.get("streams"))
	for key: Variant in streams:
		var stream_name: StringName = SerialUtil.to_string_name(key)
		if stream_name.is_empty():
			continue
		var sd: Dictionary = SerialUtil.to_dict(streams[key])
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		# Setting the seed resets the state, so the seed goes first.
		rng.seed = SerialUtil.int64_from_hex(sd.get("seed"), stream_seed(service.world_seed, stream_name))
		if sd.has("state"):
			rng.state = SerialUtil.int64_from_hex(sd.get("state"), rng.state)
		service._streams[stream_name] = rng
	return service
