class_name NetSim
extends RefCounted
## Rete disturbata: ritardo per verso, variazione e perdita. Tempo in ms fornito da chi la usa.

var latency_ms := 0.0 ## Per verso
var jitter_ms := 0.0
var loss := 0.0
var rng := RandomNumberGenerator.new()
var dropped := 0
var _queue: Array = [] ## [istante di consegna, dato]


func _init(latency := 0.0, jitter := 0.0, loss_ := 0.0, seed_ := 1) -> void:
	latency_ms = latency
	jitter_ms = jitter
	loss = loss_
	rng.seed = seed_


func push(now: float, item: Variant, droppable := true) -> void:
	if droppable and loss > 0.0 and rng.randf() < loss:
		dropped += 1
		return
	_queue.append([now + maxf(latency_ms + rng.randf_range(-jitter_ms, jitter_ms), 0.0), item])


## Restituisce i dati scaduti, in ordine di consegna (che può differire da quello di invio).
func pop(now: float) -> Array:
	var due: Array = []
	var rest: Array = []
	for q in _queue:
		(due if q[0] <= now else rest).append(q)
	_queue = rest
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return due.map(func(q: Array) -> Variant: return q[1])


func is_empty() -> bool:
	return _queue.is_empty()
