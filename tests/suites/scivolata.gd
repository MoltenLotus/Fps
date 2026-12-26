extends TestSuite
## R4 dal tasto alla simulazione: eventi veri di pad e tastiera, in locale e con rete
## imperfetta (100 ms ± 10, perdita 2%). Lo sprint si attiva una volta sola per prova.

const M := PlayerState.Mode


## Esegue `body` con ogni dispositivo e ogni rete.
func _everywhere(body: Callable, pieces: Array = []) -> void:
	var r := SlideRig.new(tree)
	for pad: bool in [true, false]:
		for net: Array in [[0.0, 0.0, 0.0], [100.0, 10.0, 0.02]]:
			var where := "%s, %s" % ["pad" if pad else "tastiera", "rete 100 ms/2%" if net[0] else "locale"]
			r.begin(pad, pieces, net[0], net[1], net[2], 11)
			body.call(r, where)
			r.release()
			r.run(60)
			check(r.starts == r.server_starts, "%s: scivolate sul client %d, sul server %d" % [where, r.starts, r.server_starts])
			check(r.worst_correction <= 0.5, "%s: correzione massima %.3f m" % [where, r.worst_correction])
			check(r.state().pos.distance_to(r.app.session.server.players[r.app.session.client.id].state.pos) < 0.01, "%s: client e server coincidono" % where)
	await r.close()


## Una scivolata intera, poi di nuovo sprint senza ripremere nulla.
func _full_slide(r: SlideRig, what: String) -> void:
	var n := r.starts
	if not check(r.until(func() -> bool: return r.state().mode == M.SLIDE, 90), "%s: nessuna scivolata" % what):
		return
	r.until(func() -> bool: return r.state().mode != M.SLIDE, 100)
	near((r.ticks - r.start_tick) / 60.0, 0.4, 0.02, "%s: durata" % what)
	near(r.start_pos.distance_to(r.state().pos), 3.0, 0.15, "%s: metri" % what)
	r.run(12)
	check(r.state().sprinting and r.state().horizontal_speed() > 7.0, "%s: lo sprint riprende da solo (%.1f m/s)" % [what, r.state().horizontal_speed()])
	check(r.starts == maxi(n, 1), "%s: scivolate %d" % [what, r.starts])


func test_tocco_a_terra() -> void:
	await _everywhere(func(r: SlideRig, where: String) -> void:
		r.start_sprint()
		r.tap_crouch()
		_full_slide(r, where)
		r.run(40)
		# La seconda senza riattivare lo sprint.
		r.starts = 0
		r.server_starts = 0
		r.tap_crouch(4)
		_full_slide(r, where + ", seconda"))


func test_tocco_in_aria() -> void:
	for delay: int in [0, 1, 10, 20, 30, 38]:
		await _everywhere(func(r: SlideRig, where: String) -> void:
			r.start_sprint()
			r.take_off()
			r.run(delay)
			r.tap_crouch(0 if delay % 20 == 0 else 3)
			_full_slide(r, "%s, tocco %d passi dopo il salto" % [where, delay]))


func test_tenuto_in_aria() -> void:
	for delay: int in [0, 1, 15, 30, 38]:
		await _everywhere(func(r: SlideRig, where: String) -> void:
			var what := "%s, tenuto da %d passi dopo il salto" % [where, delay]
			r.start_sprint()
			r.take_off()
			r.run(delay)
			r.crouch(true)
			check(r.until(func() -> bool: return r.state().mode == M.SLIDE, 90), what + ": nessuna scivolata")
			r.until(func() -> bool: return r.state().mode != M.SLIDE, 90)
			r.run(60)
			check(r.starts == 1 and r.state().crouched, "%s: resta abbassato, una sola scivolata (%d)" % [what, r.starts])
			r.crouch(false)
			r.run(15)
			check(r.state().sprinting and r.state().horizontal_speed() > 7.0, what + ": al rilascio riprende lo sprint"))


func test_subito_dopo_atterraggio() -> void:
	for delay: int in [0, 1, 3, 5]:
		await _everywhere(func(r: SlideRig, where: String) -> void:
			r.start_sprint()
			r.take_off()
			r.until(r.on_ground)
			r.run(delay)
			r.tap_crouch(2)
			_full_slide(r, "%s, %d passi dopo l'atterraggio" % [where, delay]))


func test_dopo_jetpack() -> void:
	for hold: bool in [false, true]:
		await _everywhere(func(r: SlideRig, where: String) -> void:
			r.start_sprint()
			r.take_off()
			r.run(15)
			r.jump(true)
			r.run(25)
			check(r.state().jet_on, where + ": jetpack acceso")
			r.jump(false)
			r.until(func() -> bool: return r.state().vel.y < -4.0)
			r.crouch(true)
			r.run(3)
			if not hold:
				r.crouch(false)
				_full_slide(r, where + ", dopo il jetpack")
			else:
				check(r.until(func() -> bool: return r.state().mode == M.SLIDE, 90), where + ": tenuto dopo il jetpack"))


## Corsa sul muro, salto dal muro, tocco: scivolata. Il tocco sul muro non cambia la corsa.
func test_dopo_salto_dal_muro() -> void:
	var wall := ArenaData.box("w", Vector3(-1.1, 0, -60), Vector3(-0.6, 20, 5))
	await _everywhere(func(r: SlideRig, where: String) -> void:
		r.start_sprint()
		r.take_off()
		check(r.until(func() -> bool: return r.state().mode == M.WALL, 60), where + ": aggancio")
		r.run(20)
		r.take_off()
		check(r.state().vel.y > 4.0, where + ": salto dal muro")
		r.until(func() -> bool: return r.state().vel.y < -2.0)
		r.tap_crouch(3)
		_full_slide(r, where + ", dopo il muro"), [wall])


func test_senza_sprint() -> void:
	await _everywhere(func(r: SlideRig, where: String) -> void:
		r.forward(true)
		r.run(30)
		r.tap_crouch(3)
		r.run(30)
		r.take_off()
		r.run(20)
		r.crouch(true)
		r.run(60)
		check(r.state().crouched and r.starts == 0, where + ": solo accovacciati")
		r.crouch(false)
		r.run(10)
		r.take_off()
		r.run(20)
		r.tap_crouch(3)
		r.run(60)
		check(not r.state().crouched and r.starts == 0, where + ": un tocco in aria non fa nulla"))


## Tocchi ripetuti: mai più scivolate che pressioni, stesso conto su client e server.
func test_tocchi_in_rete_non_persi() -> void:
	var r := SlideRig.new(tree)
	for seed_ in 4:
		r.begin(true, [], 100.0, 10.0, 0.02, 20 + seed_ * 2)
		r.start_sprint()
		for i in 10:
			if i % 2 == 0:
				r.take_off()
				r.run(7 + i * 3)
			r.tap_crouch(i % 3)
			r.run(115)
		check(r.starts == 10 and r.server_starts == 10, "10 tocchi: client %d, server %d" % [r.starts, r.server_starts])
		check(r.worst_correction <= 0.5, "correzione massima %.3f m" % r.worst_correction)
		r.release()
	await r.close()


## Percorso con corsa, salto, muro, scivolata e di nuovo corsa. Con `every` > 0 preme L3 (evento
## vero) ogni `every` passi, `burst` volte di fila; restituisce comando e stato di ogni passo.
func _mash_path(r: SlideRig, net: Array, every: int, burst: int, presses: Dictionary) -> Array:
	r.begin(true, [ArenaData.box("w", Vector3(-1.1, 0, -60), Vector3(-0.6, 20, -14))], net[0], net[1], net[2], 11)
	r.forward(true)
	r.run(5)
	r.sprint()
	r.run(10)
	var out := []
	for i in 420:
		match i:
			0, 100: r.jump(true)
			2, 102: r.jump(false)
			330: r.crouch(true)
			332: r.crouch(false)
		if every > 0 and i % every == 0:
			for k in burst:
				r.button(JOY_BUTTON_LEFT_STICK, true)
				r.button(JOY_BUTTON_LEFT_STICK, false)
			presses[r.state().mode] = presses.get(r.state().mode, 0) + burst
		elif every > 2 and i % every == every / 2:
			# Anche una pressione tenuta per qualche passo, non solo il tocco.
			r.button(JOY_BUTTON_LEFT_STICK, true)
		r.run(1)
		var s := r.state()
		var c: PlayerCmd = r.app.session.client._pending[-1]
		out.append([c.buttons, s.pos, s.vel, s.mode, s.sprinting])
	r.release()
	r.button(JOY_BUTTON_LEFT_STICK, false)
	r.run(60)
	return out


## L3 a raffica avanzando: a ogni passo lo stesso comando e lo stesso stato di chi non lo tocca.
func test_l3_a_raffica() -> void:
	var r := SlideRig.new(tree)
	for net: Array in [[0.0, 0.0, 0.0], [100.0, 10.0, 0.02]]:
		var calm := _mash_path(r, net, 0, 0, {})
		# 10 pressioni al secondo, 60 al secondo, e più pressioni nello stesso passo.
		for how: Array in [[6, 1], [7, 1], [1, 1], [1, 2], [3, 3]]:
			var what := "rete %d ms, %d pressioni ogni %d passi" % [net[0], how[1], how[0]]
			var presses := {}
			var got := _mash_path(r, net, how[0], how[1], presses)
			for m: PlayerState.Mode in [M.GROUND, M.AIR, M.WALL, M.SLIDE]:
				check(presses.get(m, 0) >= 3, "%s: premuto nello stato %d (%s)" % [what, m, presses])
			for i in got.size():
				if not check(got[i][0] & PlayerCmd.SPRINT != 0, "%s: sprint perso al passo %d" % [what, i]):
					break
				if not check(got[i] == calm[i], "%s: passo %d diverso da chi non preme L3" % [what, i]):
					break
	await r.close()


## Porta il giocatore nello stato voluto, in sprint.
func _reach(r: SlideRig, mode: PlayerState.Mode) -> void:
	r.begin(true, [ArenaData.box("w", Vector3(-1.1, 0, -60), Vector3(-0.6, 20, 5))])
	r.start_sprint()
	if mode == M.SLIDE:
		r.tap_crouch()
	elif mode != M.GROUND:
		if mode == M.AIR:
			r.app.session.client.state.pos.x = 20.0
			r.app.session.server.players[r.app.session.client.id].state.pos.x = 20.0
		r.take_off()
	r.until(func() -> bool: return r.state().mode == mode, 60)
	r.run(3)
	check(r.state().mode == mode, "stato %d raggiunto" % mode)


func _stick(r: SlideRig, v: Vector2) -> void:
	r.axis(JOY_AXIS_LEFT_X, v.x)
	r.axis(JOY_AXIS_LEFT_Y, v.y)


func _l3(r: SlideRig) -> void:
	r.button(JOY_BUTTON_LEFT_STICK, true)
	r.button(JOY_BUTTON_LEFT_STICK, false)


## Levetta tutta inclinata, a `deg` gradi dall'avanti: positivi a destra.
func _tilt(deg: float) -> Vector2:
	return Vector2(sin(deg_to_rad(deg)), -cos(deg_to_rad(deg)))


func _sprint_asked(r: SlideRig) -> bool:
	return r.app.session.client._pending[-1].buttons & PlayerCmd.SPRINT != 0


## Di nuovo avanti senza L3: velocità normale a ogni passo, poi L3 riaccende.
func _check_ended(r: SlideRig, what: String) -> void:
	_stick(r, Vector2(0, -1))
	for i in 150:
		r.run(1)
		if not check(not _sprint_asked(r) and not r.state().sprinting, "%s: sprint ripartito al passo %d" % [what, i]):
			break
	check(r.state().mode == M.GROUND, what + ": a terra")
	near(r.state().horizontal_speed(), 5.0, 0.1, what + ": velocità normale")
	r.sprint()
	r.run(12)
	check(r.state().sprinting and r.state().horizontal_speed() > 7.4, what + ": L3 lo riaccende")
	r.release()


## Levetta non in avanti per più di 0,25 s (15 passi), oppure indietro per due passi,
## in ogni stato: lo sprint finisce e non riparte finché non si ripreme L3.
func test_sprint_finisce_con_la_levetta() -> void:
	var r := SlideRig.new(tree)
	for mode: PlayerState.Mode in [M.GROUND, M.AIR, M.WALL, M.SLIDE]:
		for case: Array in [[Vector2.ZERO, [16, 24]], [_tilt(84), [16, 24]], [_tilt(-90), [16, 24]], [_tilt(93), [16, 24]], [_tilt(-112), [16, 24]],
				[Vector2(0, 1), [2, 10]], [_tilt(118), [2, 10]], [Vector2(0.7, 0.7), [2, 10]]]:
			for ticks: int in case[1]:
				_reach(r, mode)
				_stick(r, case[0])
				r.run(ticks)
				_check_ended(r, "stato %d, levetta %s per %d passi" % [mode, case[0], ticks])
	await r.close()


## Curva stretta o incertezza fino a 0,25 s, in ogni stato: lo sprint riprende da solo, e
## intanto la velocità a terra scende a quella normale.
func test_curva_stretta_non_annulla() -> void:
	var r := SlideRig.new(tree)
	for mode: PlayerState.Mode in [M.GROUND, M.AIR, M.WALL, M.SLIDE]:
		for stick: Vector2 in [_tilt(75), _tilt(-82), _tilt(90), _tilt(-93), _tilt(102), _tilt(-112), Vector2.ZERO]:
			for ticks: int in [0, 1, 12, 15]:
				var what := "stato %d, levetta %s per %d passi" % [mode, stick, ticks]
				_reach(r, mode)
				_stick(r, stick)
				r.run(ticks)
				if mode == M.GROUND and ticks >= 12:
					check(not r.state().sprinting and r.state().horizontal_speed() <= 5.01, what + ": intanto velocità normale")
				_stick(r, Vector2(0, -1))
				for i in 150:
					r.run(1)
					if not check(_sprint_asked(r), "%s: sprint perso al passo %d" % [what, i]):
						break
				check(r.state().sprinting and r.state().horizontal_speed() > 7.4, what + ": riprende da solo")
				r.release()
	# Levetta tutta di lato che trema di ±12° attorno a 90° e oltre.
	for phase in 6:
		for hz: float in [4.0, 7.0, 10.0]:
			_reach(r, M.GROUND)
			for i in 14:
				_stick(r, _tilt(90.0 + 12.0 * sin(TAU * hz * i / 60.0 + phase)))
				r.run(1)
			_stick(r, Vector2(0, -1))
			r.run(15)
			check(r.state().sprinting, "tremolio di lato a %d Hz, fase %d" % [hz, phase])
	# Due incertezze brevi non si sommano.
	_reach(r, M.GROUND)
	for i in 4:
		_stick(r, _tilt(90))
		r.run(12)
		_stick(r, Vector2(0, -1))
		r.run(1)
	r.run(15)
	check(r.state().sprinting, "curve ripetute")
	# La raffica di L3 con la levetta di lato non prolunga l'attesa.
	_stick(r, _tilt(90))
	for i in 24:
		_l3(r)
		r.run(1)
	check(not _sprint_asked(r), "L3 a raffica di lato: dopo 0,25 s spento")
	r.release()
	# Oltre i 45° ma ancora in avanti: velocità normale, sprint solo sospeso.
	for deg: int in [60, 75, 79]:
		_reach(r, M.GROUND)
		_stick(r, _tilt(deg))
		r.run(60)
		check(not r.state().sprinting, "a %d° velocità normale" % deg)
		_stick(r, Vector2(0, -1))
		r.run(15)
		check(r.state().sprinting, "a %d° resta attivo" % deg)
		r.release()
	await r.close()


## L3 prima della levetta: vale fino a 0,25 s, anche con la levetta di lato.
func test_l3_prima_della_levetta() -> void:
	var r := SlideRig.new(tree)
	for from: Vector2 in [Vector2.ZERO, _tilt(90), Vector2(0, 1)]:
		for case: Array in [[0, true], [6, true], [15, true], [16, false], [24, false]]:
			for mash: int in [1, 5]:
				var what := "levetta da %s, L3 x%d, avanti dopo %d passi" % [from, mash, case[0]]
				r.begin(true)
				_stick(r, from)
				r.run(30)
				for i in mash:
					_l3(r)
				r.run(case[0])
				check(not _sprint_asked(r), what + ": niente sprint prima di avanzare")
				_stick(r, Vector2(0, -1))
				r.run(30)
				check(_sprint_asked(r) == case[1] and r.state().sprinting == case[1], what)
				near(r.state().horizontal_speed(), 7.5 if case[1] else 5.0, 0.1, what + ": velocità")
				r.release()
	# Lo stesso L3 non vale una seconda volta, né dopo essere andati indietro, in pausa o scollegati.
	for how: String in ["fermo", "indietro", "pausa", "scollegato"]:
		r.begin(true)
		_l3(r)
		r.run(2)
		match how:
			"fermo":
				_stick(r, Vector2(0, -1))
				r.run(5)
				_stick(r, Vector2.ZERO)
				r.run(16)
			"indietro":
				_stick(r, Vector2(0, 1))
				r.run(2)
				_stick(r, Vector2.ZERO)
			"pausa":
				r.app.player_input.enabled = false
				r.app.player_input.resume()
			"scollegato":
				Input.joy_connection_changed.emit(0, false)
		_stick(r, Vector2(0, -1))
		r.run(20)
		check(not _sprint_asked(r), "L3, poi %s, poi avanti: velocità normale" % how)
		r.release()
	await r.close()


## In pausa e scollegando il pad lo sprint finisce subito, senza i 0,25 s.
func test_sprint_finisce_subito() -> void:
	var r := SlideRig.new(tree)
	for how: String in ["pausa", "pausa di un passo", "scollegato"]:
		_reach(r, M.GROUND)
		if how == "scollegato":
			Input.joy_connection_changed.emit(0, false)
		else:
			r.app.player_input.enabled = false
			r.run(int(how == "pausa di un passo"))
			r.app.player_input.resume()
		_check_ended(r, how)
	await r.close()


## Lo sprint sopravvive all'accovacciamento, a una deviazione in avanti e a una raffica nel mezzo.
func test_l3_sospeso_da_abbassati() -> void:
	var r := SlideRig.new(tree)
	r.begin(true)
	r.start_sprint()
	r.crouch(true)
	r.run(60)
	check(r.state().crouched, "abbassato")
	for i in 5:
		r.sprint()
		r.run(3)
	r.crouch(false)
	r.run(15)
	check(r.state().sprinting and r.state().horizontal_speed() > 7.4, "resta attivo dopo l'accovacciamento")
	r.axis(JOY_AXIS_LEFT_X, 0.6)
	r.axis(JOY_AXIS_LEFT_Y, -0.8)
	r.run(20)
	check(r.state().sprinting, "in diagonale in avanti resta attivo")
	r.axis(JOY_AXIS_LEFT_X, 0.0)
	r.release()
	await r.close()
