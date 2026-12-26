class_name GameAudio
extends Node3D
## Suoni della partita con un numero fisso di voci: al massimo VOICES insieme. I propri suoni
## escono al centro, quelli altrui dalla loro posizione e calano fino a zero a RANGE metri.

const VOICES := 24
const OWN_VOICES := 9 ## Riservate a sé stessi: i suoni altrui non possono occuparle.
const RANGE := 50.0
const BUS := "Effetti"

## Precedenza e volume (dB). A voci finite un suono ne scaccia solo uno di precedenza minore o uguale.
const PRIORITY := {"sparo": 5, "uccisione": 4, "morte": 4, "danno": 4, "colpo": 4, "ricomparsa": 3, "fine": 4, "inizio": 3,
		"jetpack~": 2, "scivolata~": 2, "muro~": 2, "passo": 0, "salto": 1, "atterraggio": 1, "scavalca": 2, "arrampica": 2}
const LEVEL := {"sparo": -5.0, "colpo": -11.0, "colpo_testa": -9.0, "uccisione": -7.0, "danno": -6.0, "morte": -5.0, "ricomparsa": -11.0, "passo": -21.0, "salto": -17.0, "scavalca": -14.0, "arrampica": -13.0,
		"atterraggio": -14.0, "jetpack~": -13.0, "scivolata~": -15.0, "muro~": -17.0, "vuoto": -14.0, "cambio": -16.0, "caricatore_via": -14.0, "caricatore_dentro": -12.0,
		"otturatore": -13.0, "pompa": -11.0, "cartuccia": -15.0, "fine": -9.0, "inizio": -13.0}


class Voice:
	var player: Node ## AudioStreamPlayer oppure AudioStreamPlayer3D.
	var priority := 0
	var since := 0
	var key := ""
	var owner := 0 ## Giocatore da cui viene; 0 = sé stessi.
	var loop := false


var own: Array[Voice] = []
var others: Array[Voice] = []
var played := {} ## Nome -> volte che è partito, per le prove.

static var _alive := 0 ## Quanti ce ne sono nell'albero.

var _count := 0
var _paused := false


func _init() -> void:
	_ensure_bus()
	for i in VOICES:
		var v := Voice.new()
		if i < OWN_VOICES:
			v.player = AudioStreamPlayer.new()
			own.append(v)
		else:
			var p := AudioStreamPlayer3D.new()
			p.max_distance = RANGE
			p.unit_size = 9.0
			p.max_db = 0.0
			p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			p.attenuation_filter_cutoff_hz = 6500.0
			p.attenuation_filter_db = -14.0
			p.panning_strength = 1.1
			v.player = p
			others.append(v)
		v.player.bus = BUS
		add_child(v.player)


func _enter_tree() -> void:
	_alive += 1
	SoundSynth.start()


## Riaprendo subito una partita, quella vecchia esce dopo l'arrivo della nuova: ferma solo l'ultima.
func _exit_tree() -> void:
	_alive -= 1
	if _alive == 0:
		SoundSynth.stop()


## Bus degli effetti con un limitatore: molti spari insieme non distorcono.
static func _ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -1.0
	AudioServer.add_bus_effect(i, limit)


## Volume generale da 0 a 1 sul bus Master; 0 = muto.
static func set_volume(amount: float) -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, amount <= 0.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(amount, 0.0001, 1.0)))


func set_paused(on: bool) -> void:
	if on == _paused:
		return
	_paused = on
	for v in own + others:
		v.player.stream_paused = on


## Un proprio suono, al centro.
func play(key: String, db := 0.0, pitch := 1.0) -> Voice:
	return _start(own, key, 0, db, pitch)


## Un suono altrui, dalla sua posizione. Oltre RANGE non parte nemmeno.
func play_at(key: String, at: Vector3, owner_id: int, db := 0.0, pitch := 1.0) -> Voice:
	var ear := get_viewport().get_camera_3d() if is_inside_tree() else null
	if ear != null and ear.global_position.distance_to(at) > RANGE:
		return null
	var v := _start(others, key, owner_id, db, pitch)
	if v != null:
		v.player.global_position = at
	return v


## Accende, sposta o spegne un suono continuo di un giocatore (0 = sé stessi).
func loop(key: String, on: bool, owner_id := 0, at := Vector3.ZERO) -> void:
	var pool := own if owner_id == 0 else others
	for v in pool:
		if v.loop and v.key == key and v.owner == owner_id and _busy(v):
			if not on:
				_silence(v)
			elif owner_id != 0:
				v.player.global_position = at
			return
	if not on or _paused:
		return
	var started := play(key) if owner_id == 0 else play_at(key, at, owner_id)
	if started != null:
		started.loop = true


## Ferma tutti i suoni continui di chi è uscito o morto.
func stop_loops(owner_id: int) -> void:
	for v in own if owner_id == 0 else others:
		if v.loop and v.owner == owner_id:
			_silence(v)


func active() -> int:
	var n := 0
	for v in own + others:
		n += int(_busy(v))
	return n


func _silence(v: Voice) -> void:
	v.player.stop()
	v.loop = false
	v.key = ""


## In pausa Godot dà `playing` falso anche se il suono è solo sospeso: la voce resta occupata.
func _busy(v: Voice) -> bool:
	return v.player.playing or (_paused and v.player.has_stream_playback())


static func _of(table: Dictionary, key: String, fallback: float) -> float:
	return table.get(key, table.get(key.get_slice("_", 0), fallback))


func _start(pool: Array[Voice], key: String, owner_id: int, db: float, pitch: float) -> Voice:
	var stream := SoundSynth.sound(key)
	if stream == null or _paused or not is_inside_tree():
		return null
	var rank := int(_of(PRIORITY, key, 2))
	var best: Voice = null
	var same: Voice = null
	var repeats := 0
	for v in pool:
		if not _busy(v):
			if best == null or _busy(best):
				best = v
			continue
		if v.key == key and v.owner == owner_id and not v.loop:
			repeats += 1
			if same == null or v.since < same.since:
				same = v
		if (best == null or _busy(best)) and v.priority <= rank and (best == null or v.priority < best.priority or (v.priority == best.priority and v.since < best.since)):
			best = v
	# Raffica: di uno stesso suono dello stesso giocatore ne bastano poche code.
	if repeats >= (5 if owner_id == 0 else 3):
		best = same
	if best == null:
		return null
	_count += 1
	best.key = key
	best.owner = owner_id
	best.priority = rank
	best.since = _count
	best.loop = false
	best.player.stream = stream
	best.player.volume_db = _of(LEVEL, key, -12.0) + db
	best.player.pitch_scale = pitch
	best.player.play()
	played[key] = played.get(key, 0) + 1
	return best
