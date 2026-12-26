extends TestSuite
## R33: contenuto dei suoni, voci, posizione, volume, avvio senza dispositivo audio.

## Ogni suono chiesto dai requisiti e la chiave che lo produce.
const REQUIRED := {
	"sparo d'assalto": "sparo_assalto", "sparo a pompa": "sparo_pompa", "sparo di precisione": "sparo_precisione", "sparo predefinito": "sparo_predefinito",
	"ricarica, via il caricatore": "caricatore_via", "ricarica, dentro": "caricatore_dentro", "ricarica a cartucce": "cartuccia", "otturatore": "otturatore", "pompa": "pompa",
	"cambio": "cambio", "caricatore vuoto": "vuoto", "colpo a segno": "colpo", "colpo alla testa": "colpo_testa", "uccisione": "uccisione", "danno subito": "danno",
	"morte": "morte", "ricomparsa": "ricomparsa", "passi": "passo_1", "salto": "salto", "scavalcare": "scavalca", "arrampicarsi": "arrampica", "jetpack": "jetpack~", "scivolata": "scivolata~", "muro": "muro~", "fine partita": "fine",
}


func _ready_audio() -> GameAudio:
	var a := GameAudio.new()
	tree.root.add_child(a)
	SoundSynth.start()
	SoundSynth.finish()
	return a


func test_r33_contenuto() -> void:
	for what: String in REQUIRED:
		check(SoundSynth.LIST.has(REQUIRED[what]), "manca: " + what)
	for key: String in SoundSynth.LIST:
		var x := SoundSynth.samples(key)
		var peak := 0.0
		var energy := 0.0
		var values := {}
		for v in x:
			peak = maxf(peak, absf(v))
			energy += v * v
			values[int(v * 2000.0)] = true
		check(peak < db_to_linear(-1.0) and peak > db_to_linear(-3.0), "%s: picco %.2f dBFS" % [key, linear_to_db(peak)])
		var rms := sqrt(energy / x.size())
		check(rms > 0.03, "%s: si sente (%.3f)" % [key, rms])
		check(values.size() > 120, "%s: forma d'onda ricca, non a gradini (%d livelli)" % [key, values.size()])
		if key.ends_with("~"):
			# Il giro si chiude: il salto tra fine e inizio è come quello tra due campioni qualsiasi.
			var steps := 0.0
			for i in range(1, x.size()):
				steps = maxf(steps, absf(x[i] - x[i - 1]))
			check(absf(x[0] - x[x.size() - 1]) <= steps, "%s: giro senza schiocchi" % key)
		else:
			check(absf(x[x.size() - 1]) < 0.01, "%s: finisce in silenzio" % key)


## Uno sparo ha transiente, corpo grave e coda: energia sia sotto 150 Hz sia sopra 1500, attacco immediato.
func test_r33_spari_corposi() -> void:
	var lengths := []
	for key: String in ["sparo_assalto", "sparo_pompa", "sparo_precisione", "sparo_predefinito"]:
		var x := SoundSynth.samples(key)
		var lp := 0.0
		var hp := 0.0
		var total := 0.0
		var low := 0.0
		var high := 0.0
		var attack := 0
		var late := 0.0
		for i in x.size():
			lp += SoundSynth._k(150.0) * (x[i] - lp)
			hp += SoundSynth._k(1500.0) * (x[i] - hp)
			total += x[i] * x[i]
			low += lp * lp
			high += (x[i] - hp) * (x[i] - hp)
			if attack == 0 and absf(x[i]) > 0.4:
				attack = i
			if i > int(0.15 * SoundSynth.RATE):
				late += x[i] * x[i]
		between(low / total, 0.10, 0.75, "%s: parte grave" % key)
		between(high / total, 0.10, 0.80, "%s: parte acuta" % key)
		check(attack < int(0.006 * SoundSynth.RATE), "%s: attacco in %d campioni" % [key, attack])
		check(late / total > 0.01, "%s: coda (%.3f)" % [key, late / total])
		lengths.append(x.size())
	check(lengths[2] > lengths[1] and lengths[1] > lengths[0], "code diverse per arma")


func test_r33_calcolo_veloce() -> void:
	SoundSynth.finish()
	SoundSynth._bank.clear()
	var a := GameAudio.new()
	var t := Time.get_ticks_usec()
	tree.root.add_child(a)
	var blocked := (Time.get_ticks_usec() - t) / 1000.0
	check(a.play("sparo_assalto") == null or SoundSynth.sound("sparo_assalto") != null, "prima che siano pronti si tace, senza errori")
	SoundSynth.finish()
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	check(blocked < 100.0, "l'avvio non si ferma (%.1f ms)" % blocked)
	check(ms < 1000.0 and SoundSynth.ready(), "tutti i suoni in %.0f ms" % ms)
	note("tutti i suoni calcolati in %.0f ms, in un altro thread" % ms)
	a.queue_free()


## Partita chiusa e riaperta durante il calcolo: l'uscita non aspetta tutti i suoni, e alla fine
## ci sono tutti, uguali a quelli calcolati senza interruzioni.
func test_r33_chiusura_durante_il_calcolo() -> void:
	await tree.process_frame # Escono i GameAudio delle prove precedenti.
	check(GameAudio._alive == 0, "nessun altro GameAudio")
	SoundSynth.finish()
	SoundSynth._bank.clear()
	var partial := 0
	var before := 0
	var worst := 0.0
	for i in 4:
		var a := GameAudio.new()
		tree.root.add_child(a)
		var from := Time.get_ticks_msec()
		while SoundSynth._bank_size() == before and Time.get_ticks_msec() - from < 5000:
			OS.delay_msec(1)
		var t := Time.get_ticks_usec()
		tree.root.remove_child(a)
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		a.free()
		var size := SoundSynth._bank_size()
		check(size > before, "giro %d: riprende da dove era (%d, poi %d)" % [i, before, size])
		check(SoundSynth._task < 0, "giro %d: nessun calcolo dopo l'uscita" % i)
		partial += int(not SoundSynth.ready())
		before = size
	check(partial > 0, "almeno un'uscita ha interrotto il calcolo")
	note("uscita durante il calcolo: al massimo %.0f ms" % worst)
	# La nuova partita entra prima che la vecchia esca: il calcolo non si ferma.
	var old := GameAudio.new()
	tree.root.add_child(old)
	var fresh := GameAudio.new()
	tree.root.add_child(fresh)
	tree.root.remove_child(old)
	old.free()
	var start := Time.get_ticks_msec()
	while not SoundSynth.ready() and Time.get_ticks_msec() - start < 10000:
		await tree.process_frame
	check(SoundSynth.ready(), "partita riaperta: tutti i suoni presenti")
	SoundSynth.finish()
	for key: String in SoundSynth.LIST:
		var s := SoundSynth.sound(key)
		check(s != null and s.data == SoundSynth.build(key).data, key + ": identico")
	fresh.queue_free()


func test_r33_voci() -> void:
	var a := _ready_audio()
	check(GameAudio.VOICES == 24 and a.find_children("*", "AudioStreamPlayer*", true, false).size() <= 24, "24 voci in tutto")
	for i in 200:
		a.play_at("sparo_precisione", Vector3(i % 20, 0, 0), i % 7 + 2)
		a.play_at("passo_1", Vector3(i % 20, 0, 0), i % 7 + 2)
		a.play("colpo")
		check(a.active() <= 24, "voci attive %d" % a.active())
	check(a.active() > 15, "voci usate: %d" % a.active())
	# Anche con tutto occupato il proprio sparo parte, sempre.
	for i in 40:
		a.play("uccisione")
		check(a.play("sparo_assalto") != null, "il proprio sparo ha la precedenza")
	check(a.active() <= 24, "voci attive %d" % a.active())
	# Un passo non scaccia uno sparo.
	for v in a.others:
		v.player.stop()
	for i in a.others.size():
		a.play_at("sparo_precisione", Vector3.ZERO, 100 + i)
	check(a.play_at("passo_1", Vector3.ZERO, 3) == null, "i passi non tolgono la voce agli spari")
	check(a.play_at("sparo_pompa", Vector3.ZERO, 3) != null, "uno sparo nuovo sostituisce il più vecchio")
	a.queue_free()


func test_r33_posizione() -> void:
	var a := _ready_audio()
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.make_current()
	for v in a.others:
		var p: AudioStreamPlayer3D = v.player
		check(p.max_distance == 50.0 and p.bus == GameAudio.BUS, "calano fino a zero a 50 m")
	var near_voice := a.play_at("sparo_assalto", Vector3(0, 0, -49), 2)
	check(near_voice != null and near_voice.player.global_position == Vector3(0, 0, -49), "a 49 m parte, dalla sua posizione")
	check(a.play_at("sparo_assalto", Vector3(0, 0, -51), 2) == null, "a 51 m no")
	check(a.play("sparo_assalto").player is AudioStreamPlayer, "i propri suoni al centro")
	cam.queue_free()
	a.queue_free()


func test_r33_suoni_continui() -> void:
	var a := _ready_audio()
	for i in 5:
		a.loop("jetpack~", true)
		a.loop("jetpack~", true, 4, Vector3(i, 0, 0))
	check(a.active() == 2 and a.played["jetpack~"] == 2, "uno solo a testa (%d)" % a.active())
	check(a.others.any(func(v: GameAudio.Voice) -> bool: return v.loop and v.player.global_position == Vector3(4, 0, 0)), "segue chi vola")
	a.loop("jetpack~", false)
	check(a.active() == 1, "spento il proprio")
	a.stop_loops(4)
	check(a.active() == 0, "spento quello di chi è uscito")
	a.queue_free()


func test_r33_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	GameAudio.set_volume(0.5)
	near(AudioServer.get_bus_volume_db(bus), -6.02, 0.05, "metà volume")
	GameAudio.set_volume(0.0)
	check(AudioServer.is_bus_mute(bus), "0 = muto")
	GameAudio.set_volume(1.0)
	check(not AudioServer.is_bus_mute(bus) and absf(AudioServer.get_bus_volume_db(bus)) < 0.01, "volume pieno")
	var a := _ready_audio()
	var fx := AudioServer.get_bus_index(GameAudio.BUS)
	check(AudioServer.get_bus_send(fx) == &"Master" and AudioServer.get_bus_effect(fx, 0) is AudioEffectHardLimiter, "limitatore prima del volume generale")
	a.queue_free()


## Ogni evento della partita ha il suo suono. In queste prove non c'è un dispositivo audio: il
## motore usa il driver muto e tutto gira lo stesso.
func test_r33_eventi_e_nessun_dispositivo() -> void:
	check(AudioServer.get_driver_name() == "Dummy", "prova senza dispositivo (%s)" % AudioServer.get_driver_name())
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	r.app._begin(Session.solo(1, BotBrain.Difficulty.NORMAL, 3))
	while r.app.view == null or r.app.view._avatars.is_empty():
		await tree.physics_frame
	await r.frames(5)
	r.app.set_physics_process(false)
	var c := r.app.session.client
	var other: int = c.remote_ids()[0]
	var audio := r.app.view.audio
	audio.played.clear()
	var hit := Protocol.Hit.new()
	c.hit_confirmed.emit(hit)
	hit.head = true
	c.hit_confirmed.emit(hit)
	c.damaged.emit(Protocol.Damage.new())
	c.dry_fired.emit()
	var kill := Protocol.Kill.new()
	kill.killer = c.id
	kill.victim = other
	c.killed.emit(kill)
	kill.killer = other
	kill.victim = c.id
	c.killed.emit(kill)
	c.respawned.emit()
	var change := Protocol.MatchChange.new()
	change.phase = Protocol.Phase.OVER
	c.match_changed.emit(change)
	for key: String in ["colpo", "colpo_testa", "danno", "vuoto", "uccisione", "morte", "ricomparsa", "fine"]:
		check(audio.played.has(key), "evento senza suono: %s (%s)" % [key, audio.played.keys()])
	await r.close()


## Salto, passi, jetpack, scivolata e muro si sentono giocando davvero.
func test_r33_movimento() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	r.app.view._rng.seed = 8
	var d := MixedDriver.new(8)
	var ends := {} ## Numero del suono -> passo in cui finisce.
	for i in 3000:
		# Cinquanta secondi di gioco durano meno di uno vero: il mixer va in tempo reale e terrebbe
		# occupate tutte le voci. Ognuna si libera quando il suo suono finisce nel tempo della partita.
		for v in r.app.view.audio.own:
			if v.player.playing and not v.loop:
				if not ends.has(v.since):
					ends[v.since] = i + ceili(v.player.stream.get_length() / v.player.pitch_scale * 60.0)
				if i >= ends[v.since]:
					v.player.stop()
		var cmd := d.next(r.state())
		r.app.player_input.yaw = cmd.yaw_rad()
		r.app.session.tick(cmd)
		r.app.view._process(1.0 / 60.0)
	var played := r.app.view.audio.played
	for key: String in ["salto", "atterraggio", "jetpack~", "scivolata~", "muro~", "passo_1", "passo_2", "passo_3", "passo_4"]:
		check(played.has(key), "mai sentito: %s (%s)" % [key, played])
	note("suoni partiti: %s" % played)
	await r.close()


## Pausa in solitaria: quando la simulazione si ferma tacciono anche i suoni, poi riprendono.
func test_r33_pausa() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	await r.solo()
	var audio := r.app.view.audio
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	audio.set_paused(false)
	audio.loop("jetpack~", true)
	var running := audio.own.filter(func(v: GameAudio.Voice) -> bool: return v.player.playing)
	check(running.size() >= 1, "prima della pausa un suono è in corso (%d voci)" % running.size())
	r.state().jet_on = true
	for i in 30:
		r.app.view._process(1.0 / 60.0)
	var held := func(v: GameAudio.Voice) -> bool: return v.player.stream_paused and not v.player.playing
	check(audio._paused and running.all(held), "simulazione ferma: silenzio")
	check(audio.active() >= 1, "le voci sospese restano occupate")
	check(audio.play("colpo") == null, "in pausa non parte nulla")
	r.app.session.tick(PlayerCmd.new())
	audio.set_paused(false)
	check(running.all(func(v: GameAudio.Voice) -> bool: return v.player.playing), "ripresa: i suoni sospesi continuano")
	r.app.view._process(1.0 / 60.0)
	check(not audio._paused, "la ripresa segue la simulazione")
	audio.loop("jetpack~", true)
	audio.set_paused(true)
	audio.loop("jetpack~", false)
	audio.set_paused(false)
	check(not audio.own.any(func(v: GameAudio.Voice) -> bool: return v.key == "jetpack~" and v.player.playing), "un suono spento durante la pausa non torna alla ripresa")
	await r.close()


## Dall'applicazione, con il tasto di pausa: i suoni in corso si fermano a metà, anche quelli dei bot,
## e alla ripresa continuano. In rete la partita prosegue e si continua a sentire.
func test_r33_pausa_dall_app() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	for online: bool in [false, true]:
		if online:
			r.app.host_game(Procs.free_port(), 1)
			r.app.session.server.brain_factory = func(_d: int, _s: int) -> BotBrain: return StillBot.new()
			while r.app.view == null:
				await tree.physics_frame
		else:
			await r.solo(1)
		while r.app.view._avatars.is_empty():
			await tree.physics_frame
		await r.frames(5)
		var audio := r.app.view.audio
		var bot: int = r.app.session.client.remote_ids()[0]
		audio.play("fine")
		audio.play_at("morte", r.app.view.camera.global_position + Vector3(2, 0, 0), bot)
		await r.frames(6)
		var playing := (audio.own + audio.others).filter(func(v: GameAudio.Voice) -> bool: return v.player.playing)
		check(playing.any(func(v: GameAudio.Voice) -> bool: return v.owner == 0) and playing.any(func(v: GameAudio.Voice) -> bool: return v.owner == bot), "in corso: un suono proprio e uno altrui")
		var at := func() -> Array: return playing.map(func(v: GameAudio.Voice) -> float: return v.player.get_playback_position())
		r.key(KEY_ESCAPE, true)
		r.key(KEY_ESCAPE, false)
		check(r.app.paused, "in pausa")
		await tree.create_timer(0.1).timeout # Il mixer finisce il blocco già iniziato.
		var before: Array = at.call()
		var count := audio.played.duplicate()
		await tree.create_timer(0.3).timeout
		if online:
			check(at.call() != before, "in rete i suoni continuano")
		else:
			check(at.call() == before, "da soli sono fermi: %s poi %s" % [before, at.call()])
			check(playing.all(func(v: GameAudio.Voice) -> bool: return not v.player.playing), "nessuna voce suona")
			check(audio.played == count, "e non ne parte nessuno")
			r.app.resume()
			await tree.create_timer(0.1).timeout
			check(playing.any(func(v: GameAudio.Voice) -> bool: return v.player.playing) and at.call() != before, "alla ripresa continuano")
		r.app.stop_game()
		await tree.process_frame
	await r.close()
