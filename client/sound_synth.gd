class_name SoundSynth
extends RefCounted
## Tutti i suoni del gioco, calcolati da codice: nessun file, nessun campione di terzi.
## Uno sparo è fatto di strati: schiocco, corpo di rumore che si scurisce, colpo grave,
## meccanica e coda con qualche eco. Ogni suono esce con il picco a PEAK, sotto -1 dBFS.

const RATE := 32000
const PEAK := 0.84 ## -1,5 dBFS.
const DEFAULT := "sparo_predefinito"

## Nome -> [funzione, argomenti]. "~" in coda = si ripete senza stacchi.
const LIST := {
	"sparo_assalto": ["_shot", {"len": 0.75, "crack": 1.0, "body": 0.075, "bright": 5200.0, "dark": 700.0, "low": 150.0, "low_end": 58.0, "low_t": 0.085, "low_mix": 0.62, "tail": 0.20, "tail_mix": 0.20, "drive": 2.6, "echo": 0.16, "seed": 11}],
	"sparo_pompa": ["_shot", {"len": 1.15, "crack": 0.75, "body": 0.150, "bright": 3400.0, "dark": 320.0, "low": 105.0, "low_end": 36.0, "low_t": 0.190, "low_mix": 0.95, "tail": 0.34, "tail_mix": 0.30, "drive": 3.4, "echo": 0.22, "seed": 12}],
	"sparo_precisione": ["_shot", {"len": 1.60, "crack": 1.5, "body": 0.110, "bright": 7600.0, "dark": 420.0, "low": 125.0, "low_end": 40.0, "low_t": 0.150, "low_mix": 0.80, "tail": 0.55, "tail_mix": 0.34, "drive": 3.2, "echo": 0.42, "seed": 13}],
	"sparo_predefinito": ["_shot", {"len": 0.60, "crack": 0.9, "body": 0.060, "bright": 4300.0, "dark": 800.0, "low": 175.0, "low_end": 75.0, "low_t": 0.065, "low_mix": 0.55, "tail": 0.15, "tail_mix": 0.16, "drive": 2.2, "echo": 0.12, "seed": 14}],
	"caricatore_via": ["_mech", {"len": 0.22, "hits": [[0.0, 1900.0, 0.7], [0.035, 900.0, 0.6]], "slide": [0.04, 0.10, 1500.0, 0.25], "seed": 21}],
	"caricatore_dentro": ["_mech", {"len": 0.24, "hits": [[0.05, 700.0, 1.0], [0.062, 2300.0, 0.6]], "slide": [0.0, 0.05, 1200.0, 0.22], "seed": 22}],
	"otturatore": ["_mech", {"len": 0.30, "hits": [[0.0, 2100.0, 0.6], [0.13, 1300.0, 1.0], [0.142, 3100.0, 0.5]], "slide": [0.01, 0.11, 2400.0, 0.30], "seed": 23}],
	"pompa": ["_mech", {"len": 0.42, "hits": [[0.0, 950.0, 0.7], [0.10, 700.0, 0.9], [0.27, 620.0, 1.0], [0.282, 1900.0, 0.5]], "slide": [0.0, 0.26, 1300.0, 0.34], "seed": 24}],
	"cartuccia": ["_mech", {"len": 0.16, "hits": [[0.0, 1100.0, 0.6], [0.055, 1700.0, 0.9]], "slide": [0.005, 0.05, 1700.0, 0.25], "seed": 25}],
	"cambio": ["_mech", {"len": 0.30, "hits": [[0.17, 800.0, 0.7], [0.19, 1500.0, 0.4]], "slide": [0.0, 0.20, 800.0, 0.55], "seed": 26}],
	"vuoto": ["_mech", {"len": 0.10, "hits": [[0.0, 2600.0, 1.0], [0.018, 1500.0, 0.6]], "seed": 27}],
	"colpo": ["_hit", {"len": 0.12, "tone": 1250.0, "seed": 31}],
	"colpo_testa": ["_hit", {"len": 0.20, "tone": 2100.0, "ring": 0.6, "seed": 32}],
	"uccisione": ["_kill", {"len": 0.42, "seed": 33}],
	"danno": ["_thump", {"len": 0.26, "from": 170.0, "to": 70.0, "t": 0.060, "noise": 0.55, "cut": 900.0, "seed": 41}],
	"morte": ["_thump", {"len": 0.95, "from": 120.0, "to": 34.0, "t": 0.260, "noise": 0.45, "cut": 420.0, "seed": 42}],
	"ricomparsa": ["_rise", {"len": 0.70, "seed": 43}],
	"passo_1": ["_step", {"len": 0.13, "seed": 51}],
	"passo_2": ["_step", {"len": 0.13, "seed": 52}],
	"passo_3": ["_step", {"len": 0.13, "seed": 53}],
	"passo_4": ["_step", {"len": 0.13, "seed": 54}],
	"salto": ["_cloth", {"len": 0.24, "seed": 55}],
	"scavalca": ["_heave", {"len": 0.22, "low": 125.0, "cut": 2600.0, "hand": 0.030, "seed": 57}],
	"arrampica": ["_heave", {"len": 0.29, "low": 72.0, "cut": 1500.0, "hand": 0.050, "seed": 58}],
	"atterraggio": ["_thump", {"len": 0.24, "from": 130.0, "to": 55.0, "t": 0.050, "noise": 0.7, "cut": 1100.0, "seed": 56}],
	"jetpack~": ["_burn", {"len": 1.0, "cut": 1100.0, "rumble": 0.55, "hiss": 0.22, "seed": 61}],
	"scivolata~": ["_burn", {"len": 0.8, "cut": 2100.0, "rumble": 0.25, "hiss": 0.35, "grit": 0.7, "seed": 62}],
	"muro~": ["_burn", {"len": 0.8, "cut": 1500.0, "rumble": 0.45, "hiss": 0.16, "grit": 0.5, "seed": 63}],
	"inizio": ["_brass", {"len": 0.9, "notes": [146.8, 220.0], "seed": 71}],
	"fine": ["_brass", {"len": 1.9, "notes": [110.0, 164.8, 220.0], "seed": 72}],
}

static var _bank := {} ## Nome -> AudioStreamWAV.
static var _task := -1
static var _stopping := false
static var _lock := Mutex.new() ## Protegge _bank e _stopping.


## Avvia il calcolo dei suoni che mancano; si può chiamare più volte. Un solo thread, un suono
## dopo l'altro: GDScript 4.8 riscrive senza protezione le istruzioni con operandi non tipizzati
## alla prima esecuzione, e la stessa funzione su più thread può far cadere il programma.
static func start() -> void:
	if _task < 0 and not ready():
		_stopping = false
		_task = WorkerThreadPool.add_task(_build_missing.bind(LIST.keys()), true, "suoni")


static func _build_missing(keys: Array) -> void:
	for key: String in keys:
		_lock.lock()
		var stopping := _stopping
		var done := _bank.has(key)
		_lock.unlock()
		if stopping:
			return
		if not done:
			var s := build(key)
			_lock.lock()
			_bank[key] = s
			_lock.unlock()


## Aspetta tutti i suoni.
static func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Interrompe il calcolo dopo il suono in corso; start() lo riprende da lì. Va chiamata prima di
## chiudere il programma.
static func stop() -> void:
	_lock.lock()
	_stopping = true
	_lock.unlock()
	finish()


## Null se non è ancora pronto: chi suona salta il suono.
static func sound(key: String) -> AudioStreamWAV:
	_lock.lock()
	var s: AudioStreamWAV = _bank.get(key)
	_lock.unlock()
	return s


static func ready() -> bool:
	return _bank_size() == LIST.size()


static func _bank_size() -> int:
	_lock.lock()
	var n := _bank.size()
	_lock.unlock()
	return n


## Suono dello sparo per la chiave `WeaponDef.sound`; vuota o sconosciuta = predefinito.
static func shot_key(sound_key: String) -> String:
	return "sparo_" + sound_key if LIST.has("sparo_" + sound_key) else DEFAULT


## Nel gioco la chiama solo il thread dei suoni.
static func build(key: String) -> AudioStreamWAV:
	var data := samples(key)
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(data[i] * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	if key.ends_with("~"):
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = data.size()
	return s


static func samples(key: String) -> PackedFloat32Array:
	var recipe: Array = LIST[key]
	var o: Dictionary = recipe[1]
	var out := PackedFloat32Array()
	out.resize(int(o.len * RATE))
	match recipe[0]:
		"_shot": _shot(out, o)
		"_mech": _mech(out, o)
		"_hit": _hit(out, o)
		"_kill": _kill(out, o)
		"_thump": _thump(out, o)
		"_rise": _rise(out, o)
		"_step": _step(out, o)
		"_cloth": _cloth(out, o)
		"_heave": _heave(out, o)
		"_burn": return _finish(_burn(out, o), true)
		"_brass": _brass(out, o)
	return _finish(out, false)


## Toglie la componente continua, porta il picco al valore voluto e chiude senza schiocchi.
static func _finish(x: PackedFloat32Array, loop: bool) -> PackedFloat32Array:
	var n := x.size()
	var prev := 0.0
	var hp := 0.0
	var peak := 1e-6
	for i in n:
		if not loop:
			hp = 0.9965 * (hp + x[i] - prev)
			prev = x[i]
			x[i] = hp * minf((n - i) / 700.0, 1.0)
		peak = maxf(peak, absf(x[i]))
	var gain := PEAK / peak
	for i in n:
		x[i] *= gain
	return x


static func _k(cut: float) -> float:
	return 1.0 - exp(-TAU * cut / RATE)


static func _shot(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var n := x.size()
	var bright: float = o.bright
	var dark: float = o.dark
	var body: float = o.body
	var crack: float = o.crack
	var low_mix: float = o.low_mix
	var tail_mix: float = o.tail_mix
	var drive: float = o.drive
	var body_dec := exp(-1.0 / (body * RATE))
	var crack_dec := exp(-1.0 / (0.0022 * RATE))
	var low_dec := exp(-1.0 / (float(o.low_t) * RATE))
	var tail_dec := exp(-1.0 / (float(o.tail) * RATE))
	var sweep_dec := exp(-1.0 / (body * 0.55 * RATE))
	var pitch_dec := exp(-1.0 / (float(o.low_t) * 0.45 * RATE))
	var e_body := 1.0
	var e_crack := 1.0
	var e_low := 1.0
	var e_tail := 1.0
	var sweep := 1.0
	var glide := 1.0
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var d := 0.0
	var hp := 0.0
	var phase := 0.0
	var k_tail := _k(dark * 1.7)
	var low_end: float = o.low_end
	var low_span: float = o.low - low_end
	var k := _k(bright)
	for i in n:
		if i & 15 == 0:
			k = 1.0 - exp(-TAU * (dark + (bright - dark) * sweep) / RATE)
		var w := rng.randf() * 2.0 - 1.0
		# Corpo: due poli che si chiudono, così lo sparo si scurisce mentre decade.
		a += k * (w - a)
		b += k * (a - b)
		hp += 0.012 * (b - hp)
		phase += (low_end + low_span * glide) / RATE
		var v := (b - hp) * 6.0 * e_body + w * crack * e_crack + sin(phase * TAU) * low_mix * e_low
		c += k_tail * (w - c)
		d += k_tail * (c - d)
		v = v * drive
		v = v / (1.0 + absf(v)) # Saturazione morbida: dà corpo senza strappi.
		x[i] = v + d * tail_mix * 5.0 * e_tail * (1.0 - e_crack)
		e_body *= body_dec
		e_crack *= crack_dec
		e_low *= low_dec
		e_tail *= tail_dec
		sweep *= sweep_dec
		glide *= pitch_dec
	# Prime riflessioni: scurite e sempre più deboli.
	var amount: float = o.echo
	for tap: Array in [[0.031, 0.9], [0.067, 0.7], [0.118, 0.5], [0.193, 0.35]]:
		var lag := int(tap[0] * RATE)
		var g: float = tap[1] * amount
		var lp := 0.0
		for i in range(n - 1, lag - 1, -1):
			lp += 0.18 * (x[i - lag] - lp)
			x[i] += lp * g


## Pezzi di metallo e polimero: colpi brevi con poche risonanze smorzate, più uno strofinio.
static func _mech(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var n := x.size()
	for h: Array in o.hits:
		var from := int(h[0] * RATE)
		var f: float = h[1]
		var g: float = h[2]
		var steps := mini(n - from, int(0.07 * RATE))
		var modes := [[f, 0.0100, 0.60], [f * 1.71, 0.0065, 0.55], [f * 2.63, 0.0042, 0.50], [f * 0.43, 0.0140, 0.22]]
		for m: Array in modes:
			# Risonatore a due poli: costa due moltiplicazioni a campione.
			var r := exp(-1.0 / (m[1] * RATE))
			var c1 := 2.0 * r * cos(TAU * m[0] / RATE)
			var c2 := -r * r
			var y1 := 0.0
			var y2 := 0.0
			var gain: float = m[2] * g * sin(TAU * m[0] / RATE)
			for i in steps:
				var hit := (rng.randf() * 2.0 - 1.0 + 0.15) * gain if i < 40 else 0.0
				var y := c1 * y1 + c2 * y2 + hit
				y2 = y1
				y1 = y
				x[from + i] += y * 0.25
		# Lo schiocco del contatto.
		for i in mini(steps, 90):
			x[from + i] += (rng.randf() * 2.0 - 1.0) * g * 0.22 * exp(-i / 22.0)
	if o.has("slide"):
		var s: Array = o.slide
		var from := int(s[0] * RATE)
		var steps := mini(int((s[1] - s[0]) * RATE), n - from)
		var k := _k(s[2])
		var a := 0.0
		var b := 0.0
		for i in steps:
			var t := i / float(steps)
			a += k * (rng.randf() * 2.0 - 1.0 - a)
			b += 0.05 * (a - b)
			x[from + i] += (a - b) * float(s[3]) * sin(PI * t) * (0.75 + 0.25 * sin(t * 90.0))


## Conferma di un colpo a segno: tocco secco, non un bip.
static func _hit(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var tone: float = o.tone
	var ring: float = o.get("ring", 0.0)
	var lp := 0.0
	for i in x.size():
		var t := i / float(RATE)
		lp += 0.5 * (rng.randf() * 2.0 - 1.0 - lp)
		x[i] = lp * exp(-t / 0.004) * 0.9 + sin(TAU * tone * t) * exp(-t / 0.014) * 0.5 + sin(TAU * tone * 0.5 * t) * exp(-t / 0.022) * 0.45 \
				+ sin(TAU * tone * 1.483 * t) * exp(-t / 0.050) * 0.35 * ring


static func _kill(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var lp := 0.0
	for i in x.size():
		var t := i / float(RATE)
		lp += 0.35 * (rng.randf() * 2.0 - 1.0 - lp)
		var v := sin(TAU * (62.0 * t + 1.6 * (1.0 - exp(-t / 0.030)))) * exp(-t / 0.095) * 0.9 + lp * exp(-t / 0.006) * 0.8
		var u := t - 0.055
		if u > 0.0:
			v += (sin(TAU * 740.0 * u) * 0.32 + sin(TAU * 1108.0 * u) * 0.20 + sin(TAU * 1747.0 * u) * 0.10) * exp(-u / 0.075) * minf(u * 900.0, 1.0)
		x[i] = v


static func _thump(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var k := _k(o.cut)
	var to: float = o.to
	var span: float = o.from - to
	var t0: float = o.t
	var noise: float = o.noise
	var a := 0.0
	var b := 0.0
	var phase := 0.0
	for i in x.size():
		var t := i / float(RATE)
		a += k * (rng.randf() * 2.0 - 1.0 - a)
		b += k * (a - b)
		phase += (to + span * exp(-t / (t0 * 0.6))) / RATE
		var v := sin(phase * TAU) * exp(-t / t0) * 1.3 + b * noise * 3.5 * exp(-t / (t0 * 0.8))
		x[i] = v / (1.0 + 0.5 * absf(v)) * minf(t * 900.0, 1.0)


## Ricomparsa: soffio che si apre su un accordo tenue.
static func _rise(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var a := 0.0
	var b := 0.0
	var length: float = o.len
	for i in x.size():
		var t := i / float(RATE)
		var p := t / length
		var k := 0.02 + 0.25 * p * p
		a += k * (rng.randf() * 2.0 - 1.0 - a)
		b += 0.02 * (a - b)
		var env := sin(PI * pow(p, 0.7))
		x[i] = (a - b) * env * 0.9 + (sin(TAU * 196.0 * t) + sin(TAU * 293.7 * t) * 0.7 + sin(TAU * 392.4 * t) * 0.4) * 0.16 * env * p


static func _step(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var f := rng.randf_range(82.0, 110.0)
	var k := _k(rng.randf_range(900.0, 1500.0))
	var gap := rng.randf_range(0.022, 0.032) # Prima il tacco, poi la punta.
	var a := 0.0
	var b := 0.0
	for i in x.size():
		var t := i / float(RATE)
		a += k * (rng.randf() * 2.0 - 1.0 - a)
		b += 0.03 * (a - b)
		var u := t - gap
		x[i] = sin(TAU * f * t) * exp(-t / 0.018) * 0.8 + (a - b) * (exp(-t / 0.008) * 1.6 + (exp(-u / 0.020) * 1.0 if u > 0.0 else 0.0))


static func _cloth(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var a := 0.0
	var b := 0.0
	for i in x.size():
		var t := i / float(RATE)
		a += 0.22 * (rng.randf() * 2.0 - 1.0 - a)
		b += 0.04 * (a - b)
		x[i] = (a - b) * (exp(-t / 0.012) * 0.8 + sin(PI * minf(t / 0.2, 1.0)) * 0.45) + sin(TAU * (120.0 - 120.0 * t) * t) * exp(-t / 0.025) * 0.6


## Mano che si appoggia al bordo e stoffa che striscia mentre il corpo passa.
static func _heave(x: PackedFloat32Array, o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var k := _k(o.cut)
	var low: float = o.low
	var hand: float = o.hand
	var length: float = o.len
	var a := 0.0
	var b := 0.0
	for i in x.size():
		var t := i / float(RATE)
		a += k * (rng.randf() * 2.0 - 1.0 - a)
		b += 0.03 * (a - b)
		var rub := pow(sin(PI * minf(t / length, 1.0)), 0.8) * (0.8 + 0.2 * sin(t * 70.0))
		var u := t - hand
		var press := sin(TAU * low * u) * exp(-u / 0.030) * minf(u * 700.0, 1.0) + (a - b) * exp(-u / 0.007) * 1.4 if u > 0.0 else 0.0
		x[i] = (a - b) * rub * 0.55 + press * 0.9


## Rumori continui: si calcola un pezzo in più e lo si fonde con l'inizio, così il giro non si sente.
static func _burn(x: PackedFloat32Array, o: Dictionary) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = o.seed
	var n := x.size()
	var fade := n / 4
	var k := _k(o.cut)
	var rumble: float = o.rumble
	var hiss: float = o.hiss
	var grit: float = o.get("grit", 0.0)
	var a := 0.0
	var b := 0.0
	var low := 0.0
	var low2 := 0.0
	var sub := 0.0
	var rough := 0.0
	var extra := PackedFloat32Array()
	extra.resize(fade)
	for i in n + fade + 2000:
		var w := rng.randf() * 2.0 - 1.0
		a += k * (w - a)
		b += k * (a - b)
		low += 0.014 * (w - low)
		low2 += 0.014 * (low - low2)
		sub += 0.008 * (low2 - sub) # Sotto i 40 Hz non si sente: toglie solo spazio.
		rough += 0.004 * ((rng.randf() * 2.0 - 1.0) - rough)
		var v := b * (1.0 + grit * rough * 14.0) + (low2 - sub) * rumble * 11.0 + (w - a) * hiss * 0.35
		v = v / (1.0 + 0.6 * absf(v))
		var j := i - 2000 # I filtri partono da zero: l'inizio si scarta.
		if j >= n:
			extra[j - n] = v
		elif j >= 0:
			x[j] = v
	for i in fade:
		var t := i / float(fade)
		x[i] = x[i] * sqrt(t) + extra[i] * sqrt(1.0 - t)
	return x


## Segnale di partita: note gravi con armoniche che si spengono, senza melodia.
static func _brass(x: PackedFloat32Array, o: Dictionary) -> void:
	var n := x.size()
	var notes: Array = o.notes
	for j in notes.size():
		var f: float = notes[j]
		var from := int(j * 0.11 * RATE)
		var p := 0.0
		var step := f / RATE
		for i in range(from, n):
			var t := (i - from) / float(RATE)
			p += step
			var open := exp(-t / 0.35)
			var s := sin(p * TAU)
			x[i] += (s + 0.5 * open * sin(p * TAU * 2.003) + 0.35 * open * open * sin(p * TAU * 3.0)) * minf(t * 60.0, 1.0) * exp(-t / (float(o.len) * 0.28)) * 0.5
