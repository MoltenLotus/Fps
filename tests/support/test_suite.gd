class_name TestSuite
extends RefCounted
## Base delle suite: ogni metodo test_* è una prova. Le prove possono usare await.

var tree: SceneTree
var failures: Array[String] = []
var notes: Array[String] = []
var skipped := "" ## Motivo per cui la prova non si è potuta eseguire.


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures.append(message)
	return ok


func near(actual: float, expected: float, tolerance: float, what: String) -> bool:
	return check(absf(actual - expected) <= tolerance,
			"%s: atteso %.4f ± %.4f, ottenuto %.4f" % [what, expected, tolerance, actual])


## Tolleranza dei requisiti: ±5%, ±0,1 m sotto i 2 m.
func spec(actual: float, expected: float, what: String) -> bool:
	return near(actual, expected, 0.1 if absf(expected) < 2.0 else absf(expected) * 0.05, what)


func between(actual: float, low: float, high: float, what: String) -> bool:
	return check(actual >= low and actual <= high,
			"%s: atteso tra %.4f e %.4f, ottenuto %.4f" % [what, low, high, actual])


## La prova non si può eseguire qui: non conta come passata.
func skip(reason: String) -> void:
	skipped = reason


func note(text: String) -> void:
	notes.append(text)


## Senza finestra il motore non disegna: le prove "finestra" si rilanciano da sole in una finestra.
## Restituisce true se si è già in una finestra e la prova va eseguita qui.
func in_window(suite: String, filter: String) -> bool:
	if DisplayServer.get_name() != "headless":
		return true
	if OS.execute("which", ["xvfb-run"]) != 0:
		skip("manca xvfb-run")
		return false
	var out := []
	var code := OS.execute("timeout", ["120", "xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", OS.get_executable_path(),
			"--no-header", "--path", ProjectSettings.globalize_path("res://"), "--rendering-driver", "opengl3", "--audio-driver", "Dummy",
			"-s", "tests/run.gd", "--", suite, filter], out, true)
	var text: String = out[0]
	for line in text.split("\n"):
		if line.begins_with("     - "):
			note(line.trim_prefix("     - "))
		elif line.begins_with("     ! "):
			failures.append(line.trim_prefix("     ! "))
	check(code == 0 and text.contains("SUITE %s: 1 prove, 0 fallite" % suite) and not text.contains("SCRIPT ERROR"),
			"prova in finestra non riuscita (codice %d): %s" % [code, text.right(1500)])
	return false
