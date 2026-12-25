extends SceneTree
## Esegue una suite: godot --headless -s tests/run.gd -- <suite> [filtro]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var name := args[0] if args.size() > 0 else ""
	var path := "res://tests/suites/%s.gd" % name
	if not ResourceLoader.exists(path):
		print("Suite sconosciuta: ", name)
		quit(2)
		return
	var filter := args[1] if args.size() > 1 else ""
	var failed := 0
	var total := 0
	var script: GDScript = load(path)
	for m in script.get_script_method_list():
		var method: String = m.name
		if not method.begins_with("test_") or (filter != "" and not method.contains(filter)):
			continue
		var suite: TestSuite = script.new()
		suite.tree = self
		var t0 := Time.get_ticks_msec()
		await suite.call(method)
		total += 1
		var ok := suite.failures.is_empty()
		failed += int(not ok)
		print("%s %s.%s (%d ms)" % ["PASS" if ok else "FAIL", name, method.trim_prefix("test_"), Time.get_ticks_msec() - t0])
		for n in suite.notes:
			print("     - ", n)
		for f in suite.failures:
			print("     ! ", f)
	print("SUITE %s: %d prove, %d fallite" % [name, total, failed])
	quit(0 if failed == 0 and total > 0 else 1)
