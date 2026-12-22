extends RefCounted
## 16-bit mono WAV encoding and decoding for the audio generator and its checks. A looping
## sound of n samples gets a `smpl` chunk (one forward loop over 0 .. n - 1) and its first
## sample once more at the end: Godot's importer ends the loop at the file's last sample
## and jumps back on reaching it, so with the extra one a lap is exactly n samples long
## and the step over the loop point is interpolated between the right two samples.


## What decode() found. `error` is empty when the file could be read.
class Decoded:
	extends RefCounted
	var error: String = ""
	var rate: int = 0
	var channels: int = 0
	var bits: int = 0
	## Without the extra sample of a loop.
	var samples: PackedFloat32Array = PackedFloat32Array()
	var loop: bool = false


static func encode(samples: PackedFloat32Array, rate: int, loop: bool) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	var data_size: int = (samples.size() + (1 if loop else 0)) * 2
	var smpl_size: int = 60 if loop else 0
	out.put_data("RIFF".to_ascii_buffer())
	out.put_u32(4 + 24 + 8 + data_size + (8 + smpl_size if loop else 0))
	out.put_data("WAVEfmt ".to_ascii_buffer())
	out.put_u32(16)
	out.put_u16(1) # PCM
	out.put_u16(1) # mono
	out.put_u32(rate)
	out.put_u32(rate * 2)
	out.put_u16(2)
	out.put_u16(16)
	if loop:
		out.put_data("smpl".to_ascii_buffer())
		out.put_u32(smpl_size)
		out.put_u32(0) # manufacturer
		out.put_u32(0) # product
		@warning_ignore("integer_division")
		out.put_u32(1000000000 / rate)
		out.put_u32(60) # MIDI note
		out.put_u32(0)
		out.put_u32(0)
		out.put_u32(0)
		out.put_u32(1) # loops
		out.put_u32(0)
		out.put_u32(0) # loop id
		out.put_u32(0) # forward
		out.put_u32(0)
		out.put_u32(samples.size() - 1)
		out.put_u32(0)
		out.put_u32(0) # forever
	out.put_data("data".to_ascii_buffer())
	out.put_u32(data_size)
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(data_size)
	for i: int in samples.size():
		pcm.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32768, 32767))
	if loop:
		pcm.encode_s16(samples.size() * 2, pcm.decode_s16(0))
	out.put_data(pcm)
	return out.data_array


static func decode(bytes: PackedByteArray) -> Decoded:
	var out: Decoded = Decoded.new()
	if bytes.size() < 44 or _tag(bytes, 0) != "RIFF" or _tag(bytes, 8) != "WAVE":
		out.error = "not a WAV file"
		return out
	if bytes.decode_u32(4) + 8 != bytes.size():
		out.error = "RIFF size does not match the file size"
		return out
	var format: int = 0
	var loop_begin: int = 0
	var loop_end: int = 0
	var at: int = 12
	while at + 8 <= bytes.size():
		var tag: String = _tag(bytes, at)
		var size: int = bytes.decode_u32(at + 4)
		var body: int = at + 8
		if body + size > bytes.size():
			out.error = "chunk %s runs past the end" % tag
			return out
		match tag:
			"fmt ":
				format = bytes.decode_u16(body)
				out.channels = bytes.decode_u16(body + 2)
				out.rate = bytes.decode_u32(body + 4)
				out.bits = bytes.decode_u16(body + 14)
			"smpl":
				out.loop = bytes.decode_u32(body + 28) == 1
				loop_begin = bytes.decode_u32(body + 44)
				loop_end = bytes.decode_u32(body + 48)
			"data":
				if format != 1 or out.bits != 16:
					out.error = "not 16-bit PCM"
					return out
				@warning_ignore("integer_division")
				out.samples.resize(size / 2)
				for i: int in out.samples.size():
					out.samples[i] = float(bytes.decode_s16(body + i * 2)) / 32767.0
		at = body + size + (size & 1)
	if out.samples.is_empty():
		out.error = "no samples"
	elif out.loop:
		var n: int = out.samples.size() - 1
		if loop_begin != 0 or loop_end != n - 1 or out.samples[n] != out.samples[0]:
			out.error = "loop %d..%d does not cover the file" % [loop_begin, loop_end]
		out.samples.resize(n)
	return out


static func _tag(bytes: PackedByteArray, at: int) -> String:
	return bytes.slice(at, at + 4).get_string_from_ascii()
