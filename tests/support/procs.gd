class_name Procs
extends RefCounted
## Avvia e osserva processi Godot reali.

static var _count := 0

var tree: SceneTree
var dir := ""
var pids := {} ## nome -> pid
var _ended := {}


func _init(tree_: SceneTree) -> void:
	tree = tree_
	_count += 1
	dir = "/tmp/progettofps_%d_%d" % [OS.get_process_id(), _count]
	DirAccess.make_dir_recursive_absolute(dir)


static func free_port() -> int:
	var u := PacketPeerUDP.new()
	u.bind(0, "127.0.0.1")
	var p := u.get_local_port()
	u.close()
	return p


func start(name: String, role: String, args: Array) -> void:
	var all: PackedStringArray = ["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", "%s/%s.godot.log" % [dir, name],
			"-s", "tests/net_process.gd", "--", role, "log=%s/%s.log" % [dir, name]]
	for a: String in args:
		all.append(a)
	pids[name] = OS.create_process(OS.get_executable_path(), all)


func kill(name: String) -> void:
	OS.kill(pids[name])
	_ended[name] = true


func events(name: String, ev := "") -> Array:
	var out := []
	for line in FileAccess.get_file_as_string("%s/%s.log" % [dir, name]).split("\n", false):
		var d: Variant = JSON.parse_string(line)
		if d is Dictionary and (ev == "" or d.ev == ev):
			out.append(d)
	return out


## Aspetta un evento (facoltativo: con certi valori); null se scade il tempo.
func wait(name: String, ev: String, secs: float, with := {}) -> Variant:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while true:
		for d: Dictionary in events(name, ev):
			if with.keys().all(func(k: String) -> bool: return d.get(k) == with[k]):
				return d
		if Time.get_ticks_msec() > end:
			return null
		await tree.create_timer(0.05).timeout
	return null


func stop_all() -> void:
	for name: String in pids:
		if not _ended.has(name) and events(name, "done").is_empty() and OS.is_process_running(pids[name]):
			kill(name)


func script_errors() -> Array:
	var out := []
	for name: String in pids:
		for line in FileAccess.get_file_as_string("%s/%s.godot.log" % [dir, name]).split("\n"):
			if line.contains("SCRIPT ERROR") or line.begins_with("ERROR"):
				out.append(name + ": " + line)
	return out
