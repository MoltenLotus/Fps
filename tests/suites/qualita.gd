extends TestSuite
## R15 in tempo reale: 5 minuti, 100 ms ± 10, perdita 2%, 4 client in processi separati.


func test_r15_cinque_minuti() -> void:
	var secs := float(OS.get_environment("R15_SECONDS")) if OS.has_environment("R15_SECONDS") else 300.0
	if secs != 300.0:
		note("ATTENZIONE: durata ridotta a %.0f s, non vale come prova R15" % secs)
	var q := await Quality.run(self, secs, 100.0, 10.0, 0.02)
	for i in 4:
		var d: Variant = q.clients[i]
		if not check(d != null, "client %d concluso" % i):
			continue
		check(d.corr95 <= 0.10, "client %d: correzione 95%% %.3f m" % [i, d.corr95])
		check(d.corr_max <= 0.50, "client %d: correzione massima %.3f m" % [i, d.corr_max])
		note("client %d: correzione 95%% %.4f m, max %.3f m su %d aggiornamenti; stati %s" % [i, d.corr95, d.corr_max, d.samples, d.modes])
	var r: Stats = q.remote
	check(r.values.size() > secs * 60 * 12 * 0.8, "campioni dei remoti sufficienti (%d)" % r.values.size())
	check(r.percentile(0.95) <= 0.15, "scarto remoti 95%% %.3f m" % r.percentile(0.95))
	note("remoti: scarto 95%% %.4f m, max %.3f m su %d campioni" % [r.percentile(0.95), r.top(), r.values.size()])
	check(q.stuck.is_empty(), "bloccati: %s" % "; ".join(q.stuck))
	check(q.proxy.legs.size() == 4, "quattro collegamenti nell'intermediario")
	for leg: Dictionary in q.proxy.legs:
		check(leg.up_kbit <= 256 and leg.down_kbit <= 256, "traffico entro 256 kbit/s")
		check(leg.lost > 0, "la perdita simulata è attiva")
		note("traffico client: %.0f kbit/s in uscita, %.0f in entrata; %d pacchetti persi" % [leg.up_kbit, leg.down_kbit, leg.lost])
	_check_rest(q)


## Traccia come quella del server: 60 s, un giocatore; `at` dà la posizione a ogni passo.
func _trace(at: Callable) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	for i in 3600:
		var p: Vector3 = at.call(i)
		raw.append_array([i, 1, p.x, p.y, p.z, i, 1.0])
	return raw


## Il criterio di R15 riconosce chi è bloccato davvero e non chi si muove in poco spazio.
func test_criterio_bloccato() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lap := func(i: int) -> Vector3: return Vector3(20.0 * sin(i * 0.006), 0, 0)
	for case: Array in [
		["fermo", func(_i: int) -> Vector3: return Vector3.ZERO],
		["tremolio di 20 cm", func(_i: int) -> Vector3: return Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))],
		["salti sul posto", func(i: int) -> Vector3: return Vector3(0, 1.2 * absf(sin(i * 0.07)), 0.05 * sin(i * 1.0))],
		["avanti e indietro di 1,6 m, senza uscita", func(i: int) -> Vector3: return Vector3(0.8 * sin(i * 0.1), 0, 0)],
		["tremolio solo da 25 a 36 s", func(i: int) -> Vector3: return lap.call(i) if i < 1500 or i > 2160 else lap.call(1500) + Vector3(0.1 * sin(i * 1.5), 0, 0)],
	]:
		check(not Quality.blocked(_trace(case[1]), 60.0).is_empty(), "deve risultare bloccato: " + case[0])
	for case: Array in [
		["percorso libero", lap],
		["14 s di rimbalzi in 2,8 m, poi via", func(i: int) -> Vector3: return lap.call(i) if i < 1200 or i > 2040 else lap.call(1200) + Vector3(1.4 * sin((i - 1200) * 0.0748), 0, 0)],
	]:
		var found := Quality.blocked(_trace(case[1]), 60.0)
		check(found.is_empty(), "non è bloccato: %s (%s)" % [case[0], "; ".join(found)])


## Comandi rilasciati: (a) da 1 s in poi stesso stato a parità di comando elaborato;
## (b) entro 5 s client e server sono fermi e pieni nello stesso punto, e ci restano.
func _check_rest(q: Dictionary) -> void:
	for i in 4:
		var compared := 0
		for s: Dictionary in q.states[i]:
			if s.has("server_diff"):
				compared += 1
				if not check(s.server_diff <= 0.01 and s.fuel_diff <= 0.01, "client %d (a): scarto %.4f m, carburante %.3f" % [i, s.server_diff, s.fuel_diff]):
					break
		check(compared >= 200, "client %d (a): confronti con il server %d" % [i, compared])
		if not check(q.released[i].size() == 1 and not q.states[i].is_empty(), "client %d: rilascio registrato" % i):
			continue
		var id: float = q.states[i][0].id
		var mine: Dictionary = q.rests[i][-1] if q.rests[i].size() else {}
		var theirs: Array = q.server_rests.filter(func(e: Dictionary) -> bool: return e.id == id)
		# L'ultimo passaggio registrato è a riposo: nessuno dei due è più ripartito.
		if not check(mine.get("on", false) and theirs.size() > 0 and theirs[-1].on, "client %d (b): entrambi a riposo fino alla fine" % i):
			continue
		var took: float = maxf(mine.t, theirs[-1].t) - q.released[i][0].t
		check(took <= 5.0, "client %d (b): riposo dopo %.2f s" % [i, took])
		var a := Vector3(mine.pos[0], mine.pos[1], mine.pos[2])
		var b := Vector3(theirs[-1].pos[0], theirs[-1].pos[1], theirs[-1].pos[2])
		check(a.distance_to(b) <= 0.01, "client %d (b): scarto a riposo %.4f m" % [i, a.distance_to(b)])
		note("client %d: riposo dopo %.2f s, %d confronti, passi imposti %s" % [i, took, compared, q.server.imposed.get(str(int(id)))])
