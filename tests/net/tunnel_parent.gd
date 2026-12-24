extends SceneTree
## A "game" with a running tunnel program, for test_tunnel.gd to kill:
## -s tests/net/tunnel_parent.gd -- FOLDER. Writes the number of the program into FOLDER/pid.

func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var tunnel: FakeTunnel = FakeTunnel.new(folder)
	tunnel.start(1)
	while tunnel.timing[1] == 0:
		OS.delay_msec(5)
	var file: FileAccess = FileAccess.open(folder.path_join("pid"), FileAccess.WRITE)
	file.store_string(str(tunnel.pid()))
	file.close()
	OS.delay_msec(20000)
	tunnel.stop_and_wait()
	quit()
