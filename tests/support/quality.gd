class_name Quality
extends RefCounted
## Prova R15 con processi separati: server, intermediario che disturba la rete, 4 client.


static func run(suite: TestSuite, secs: float, rtt: float, jitter: float, loss: float) -> Dictionary:
	var p := Procs.new(suite.tree)
	var port := Procs.free_port()
	var via := Procs.free_port()
	p.start("server", "server", ["port=%d" % port, "secs=%d" % (secs + 30), "trace=%s/server.bin" % p.dir])
	p.start("proxy", "proxy", ["port=%d" % via, "to=%d" % port, "rtt=%f" % rtt, "jitter=%f" % jitter, "loss=%f" % loss, "secs=%d" % (secs + 12)])
	await p.wait("server", "listening", 10)
	await p.wait("proxy", "listening", 10)
	for i in 4:
		p.start("c%d" % i, "client", ["port=%d" % via, "secs=%f" % (secs + 6), "move=%f" % secs, "seed=%d" % (40 + i), "trace=%s/c%d.bin" % [p.dir, i]])
	var out := {"clients": [], "states": [], "released": [], "rests": [], "remote": Stats.new(), "dir": p.dir}
	for i in 4:
		var done: Variant = await p.wait("c%d" % i, "done", secs + 40)
		out.clients.append(done)
		out.states.append(p.events("c%d" % i, "state"))
		out.released.append(p.events("c%d" % i, "released"))
		out.rests.append(p.events("c%d" % i, "rest"))
		suite.check(p.events("c%d" % i, "ended").is_empty(), "client %d mai scollegato" % i)
	out.proxy = await p.wait("proxy", "done", 30)
	out.server = await p.wait("server", "done", 40)
	out.server_rests = p.events("server", "rest")
	var errs := p.script_errors()
	suite.check(errs.is_empty(), "errori nei processi: %s" % "\n".join(errs))
	p.stop_all()
	var truth := {}
	var raw := FileAccess.get_file_as_bytes(p.dir + "/server.bin").to_float32_array()
	var by_seq := {}
	for i in range(0, raw.size() - 6, 7):
		var at := Vector3(raw[i + 2], raw[i + 3], raw[i + 4])
		truth[int(raw[i]) * 16 + int(raw[i + 1])] = at
		by_seq[int(raw[i + 5]) * 16 + int(raw[i + 1])] = [at, raw[i + 6]]
	for list: Array in out.states:
		for s: Dictionary in list:
			var same: Variant = by_seq.get(int(s.seq) * 16 + int(s.id))
			if same != null:
				s.server_diff = same[0].distance_to(Vector3(s.pos[0], s.pos[1], s.pos[2]))
				s.fuel_diff = absf(same[1] - s.fuel)
	out.stuck = blocked(raw, secs)
	for k in 4:
		raw = FileAccess.get_file_as_bytes("%s/c%d.bin" % [p.dir, k]).to_float32_array()
		for i in range(0, raw.size() - 4, 5):
			var t := floori(raw[i])
			var id := int(raw[i + 1])
			var a: Variant = truth.get(t * 16 + id)
			var b: Variant = truth.get((t + 1) * 16 + id)
			if a != null and b != null:
				out.remote.add(a.lerp(b, raw[i] - t).distance_to(Vector3(raw[i + 2], raw[i + 3], raw[i + 4])))
	return out


## Giocatori bloccati nella traccia del server (7 numeri per riga), una descrizione per caso.
## Chi si muove in poco spazio non è bloccato: contano la strada percorsa e la capacità di
## uscire. Bloccato vuol dire una di queste due cose, in orizzontale (saltare sul posto non vale):
## - in 10 s la strada, a spostamenti di almeno 0,5 m, non arriva a 1 m: fermo o tremolante;
## - per 30 s non si allontana mai di 3 m da dov'era: si agita, ma non riesce a uscire.
## Il giocatore simulato cambia meta di continuo: contro un ostacolo ne è sempre uscito entro 15 s.
static func blocked(raw: PackedFloat32Array, secs: float) -> Array[String]:
	const STEP := 0.5
	var tracks := {}
	for i in range(0, raw.size() - 6, 7):
		var track: PackedVector2Array = tracks.get(int(raw[i + 1]), PackedVector2Array())
		if track.size() < secs * 60:
			track.append(Vector2(raw[i + 2], raw[i + 4]))
		tracks[int(raw[i + 1])] = track
	var out: Array[String] = []
	for id: int in tracks:
		var track: PackedVector2Array = tracks[id]
		var walked := PackedFloat32Array() # Strada fino a ogni passo: il tremolio non la allunga.
		var mark := track[0]
		var total := 0.0
		for p in track:
			if p.distance_to(mark) >= STEP:
				total += p.distance_to(mark)
				mark = p
			walked.append(total)
		for from in range(0, track.size() - 600 + 1, 60):
			var way := walked[from + 599] - walked[from]
			if way < 1.0:
				out.append("giocatore %d fermo da %d s in %s: %.1f m in 10 s" % [id, from / 60, track[from], way])
				break
		for from in range(0, track.size() - 1800 + 1, 60):
			var to := from
			while to < from + 1800 and track[to].distance_to(track[from]) < 3.0:
				to += 1
			if to == from + 1800:
				out.append("giocatore %d non esce da %s: da %d s, per 30 s" % [id, track[from], from / 60])
				break
	return out
