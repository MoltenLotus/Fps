class_name Stats
extends RefCounted
## Raccolta di campioni con percentili.

var values := PackedFloat32Array()


func add(v: float) -> void:
	values.append(v)


func percentile(p: float) -> float:
	if values.is_empty():
		return NAN
	var v := values.duplicate()
	v.sort()
	return v[mini(int(p * v.size()), v.size() - 1)]


func top() -> float:
	return percentile(1.0)


func mean() -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / maxi(values.size(), 1)
