class_name FakeTunnel
extends TunnelProcess
## A TunnelProcess for tests that never goes to the internet: runs Windows' own cmd.exe, which
## writes `lines` like cloudflared does and then waits, and looks for its world on 127.0.0.1.

class FakeProgram:
	extends TunnelProgram
	## What prepare() says, and how often it was asked.
	var trouble: StringName = &""
	var asked: int = 0

	func _init(p_folder: String) -> void:
		folder = p_folder

	func is_available() -> bool:
		return true

	func path() -> String:
		return system_cmd()

	func prepare() -> StringName:
		asked += 1
		return trouble

	static func system_cmd() -> String:
		return TunnelGuard.system_folder() + "cmd.exe"


const WORDS: Array[String] = ["one-two-three-four", "five-six-seven-eight", "nine-ten-eleven-twelve"]

## The output of the next start; %s = the words of its name.
var lines: Array[String] = ["INF ^|  https://%s.trycloudflare.com  ^|", "INF Registered tunnel connection connIndex=0"]
## Ends right after its output instead of waiting.
var dies: bool = false
var starts: int = 0
## Where the way in leads: a port of 127.0.0.1. 0: the relay does not know the name.
var way_in: int = 0


func _init(folder: String, p_way_in: int = 0) -> void:
	program = FakeProgram.new(folder)
	way_in = p_way_in
	arguments = _fake_arguments
	checker = _fake_check


func pid() -> int:
	return _pid


func _fake_check(_host_name: String) -> SocketClientWire:
	var wire: SocketClientWire = SocketClientWire.new("localhost", "127.0.0.1", maxi(way_in, 1), false)
	if way_in == 0:
		wire.failure = SocketClientWire.Failure.NOT_FOUND
		wire.drop()
	return wire


func _fake_arguments(_port_number: int) -> PackedStringArray:
	var words: String = WORDS[starts % WORDS.size()]
	starts += 1
	var parts: Array[String] = []
	for line: String in lines:
		parts.append("echo %s 1>&2" % (line % words if line.contains("%s") else line))
	parts.append("exit" if dies else "set /p x=")
	return PackedStringArray(["/d", "/s", "/c", " & ".join(parts)])
