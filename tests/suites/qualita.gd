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
	check(q.stuck == 0, "%d finestre di 10 s senza movimento" % q.stuck)
	check(q.proxy.legs.size() == 4, "quattro collegamenti nell'intermediario")
	for leg: Dictionary in q.proxy.legs:
		check(leg.up_kbit <= 256 and leg.down_kbit <= 256, "traffico entro 256 kbit/s")
		check(leg.lost > 0, "la perdita simulata è attiva")
		note("traffico client: %.0f kbit/s in uscita, %.0f in entrata; %d pacchetti persi" % [leg.up_kbit, leg.down_kbit, leg.lost])
	_check_rest(q)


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
