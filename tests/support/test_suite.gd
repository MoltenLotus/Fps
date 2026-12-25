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
