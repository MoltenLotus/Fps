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
	near((r.ticks - r.start_tick) / 60.0, 0.8, 0.035, "%s: durata" % what)
	near(r.start_pos.distance_to(r.state().pos), 6.0, 0.3, "%s: metri" % what)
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


## L3: durante la scivolata può solo accendere lo sprint; fuori lo spegne.
func test_l3() -> void:
	var r := SlideRig.new(tree)
	r.begin(true)
	r.start_sprint()
	r.tap_crouch()
	r.run(1)
	r.sprint()
	r.sprint()
	_full_slide_l3(r, "L3 in scivolata")
	r.run(40)
	r.sprint()
	r.run(5)
	check(not r.state().sprinting, "ripremendo L3 si spegne")
	r.sprint()
	r.run(20)
	r.crouch(true)
	r.run(60)
	r.crouch(false)
	r.run(15)
	check(r.state().sprinting, "resta attivo dopo l'accovacciamento")
	r.forward(false)
	r.run(10)
	r.forward(true)
	r.run(20)
	check(not r.state().sprinting, "fermandosi si spegne")
	r.sprint()
	r.run(20)
	r.axis(JOY_AXIS_LEFT_Y, 1.0)
	r.run(10)
	r.forward(true)
	r.run(20)
	check(not r.state().sprinting, "indietreggiando si spegne")
	# Acceso durante una scivolata cominciata con lo sprint poi spento.
	r.sprint()
	r.run(20)
	r.take_off()
	r.run(10)
	r.sprint()
	r.tap_crouch()
	check(r.until(func() -> bool: return r.state().mode == M.SLIDE, 60), "vale lo stacco in sprint")
	r.sprint()
	_full_slide_l3(r, "riacceso in scivolata")
	r.release()
	await r.close()


func _full_slide_l3(r: SlideRig, what: String) -> void:
	r.until(func() -> bool: return r.state().mode != M.SLIDE, 90)
	r.run(12)
	check(r.state().sprinting, what + ": alla fine si corre in sprint")
