extends TestSuite
## R30: mira assistita con il pad. Nemico e fotogrammi imposti dalla prova, input simulato.

const DT := 1.0 / 60.0
const EYE := 1.65
const OFF := AimAssist.Level.OFF
const LIGHT := AimAssist.Level.LIGHT
const NORMAL := AimAssist.Level.NORMAL
const TOUCH := 0.1501 ## Levetta destra appena fuori dalla zona morta: in uso, ma non gira.
const HALF := 0.15 + 0.85 * 0.5 ## Levetta a metà corsa: con la curva Standard un quarto della velocità.

var r: AppRig
var pi: PlayerInput
var enemy: Protocol.RemoteView


## Io fermo nell'origine e un nemico davanti, a `distance` metri verso -Z.
func _begin(distance := 15.0, pieces: Array = []) -> void:
	r = AppRig.new(tree)
	r.app.settings.reset_controller()
	await r.solo()
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	pi = r.app.player_input
	pi.set_process(false)
	var c := r.app.session.client
	c.sim = PlayerSim.new(SimWorld.new(pieces + [ArenaData.box("floor", Vector3(-200, -1, -200), Vector3(200, 0, 200))], c.cfg), c.cfg)
	c.state.pos = Vector3.ZERO
	c.previous_pos = Vector3.ZERO
	c.visual_offset = Vector3.ZERO
	enemy = _enemy(5, Vector3(0, 0, -distance))
	c._remotes = {5: [[0, enemy]]}
	pi._hands_off = INF
	r.axis(JOY_AXIS_LEFT_X, 1.0) # Ci si sposta, senza girare.
	pi._process(DT)
	_aim(0.0)


func _enemy(id: int, at: Vector3) -> Protocol.RemoteView:
	var v := Protocol.RemoteView.new()
	v.id = id
	v.pos = at
	return v


## Punta di lato, `degrees` a sinistra del busto.
func _aim(degrees: float) -> void:
	var d := enemy.pos + HitZones.chest(enemy.low(), GameConfig.new()) - Vector3(0, EYE, 0)
	pi.yaw = atan2(-d.x, -d.z) + deg_to_rad(degrees)
	pi.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _ads(weapon: int, amount := 1.0) -> void:
	r.state().weapon = weapon
	r.state().aim = roundi(r.app.session.client.cfg.weapons[weapon].aim_ticks * amount)


## Velocità rimasta alla levetta destra a `degrees` dal busto: un istante, così il mirino non si sposta.
func _slowdown(degrees: float, stick := HALF) -> float:
	const MOMENT := 0.001
	pi._assist.reset()
	_aim(degrees)
	r.axis(JOY_AXIS_RIGHT_X, stick)
	var from := pi.yaw
	pi._process(MOMENT)
	var x := (stick - 0.15) / 0.85
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	return -rad_to_deg(angle_difference(from, pi.yaw)) / (180.0 * x * x * MOMENT / pi.zoom())


## Il nemico si sposta di lato: parte del suo spostamento angolare seguita dalla visuale.
func _follow(speed: float, frames := 10, dt := DT) -> float:
	for i in 12: # L'inseguimento è pieno dopo 0,1 s sullo stesso bersaglio.
		pi._process(DT)
	var d := Vector2(enemy.pos.x, -enemy.pos.z)
	var from := pi.yaw
	for i in frames:
		enemy.pos.x += speed * dt
		pi._process(dt)
	return -angle_difference(from, pi.yaw) / (d.angle() - Vector2(enemy.pos.x, -enemy.pos.z).angle()) if speed != 0.0 else -rad_to_deg(angle_difference(from, pi.yaw))


func _right_only() -> void:
	r.axis(JOY_AXIS_LEFT_X, 0.0)
	r.axis(JOY_AXIS_RIGHT_X, TOUCH)


func _look() -> Vector2:
	return Vector2(pi.yaw, pi.pitch)


## Bordo della zona e ampiezza del corpo come nella tabella dei requisiti.
func test_zona() -> void:
	await _begin()
	for case: Array in [[5.0, 3.66, 9.15], [15.0, 1.22, 3.06], [30.0, 0.61, 2.5]]:
		enemy.pos.z = -case[0]
		for side: float in [-1.0, 1.0]:
			near(_slowdown(case[1] * 0.95 * side), 0.35, 0.002, "%.0f m: pieno sul corpo" % case[0])
			near(_slowdown(case[2] * 1.03 * side), 1.0, 1e-4, "%.0f m: niente oltre il bordo" % case[0])
		between(_slowdown(case[2] * 0.97), 0.95, 0.99999, "%.0f m: quasi niente al bordo" % case[0])
	# Mai un salto, nemmeno da vicinissimo e a mira a metà.
	for distance: float in [0.8, 2.0, 8.0, 15.0, 40.0]:
		for amount: float in [0.0, 0.5, 1.0]:
			enemy.pos.z = -distance
			_ads(0, amount)
			var was := _slowdown(0.0)
			var span := 60.0 if distance < 1.0 else 12.0
			for i in 200:
				var now := _slowdown((i + 1) * span / 200.0)
				if not check(now >= was - 0.004 and now - was < 0.2, "%.1f m, mira %.1f: cala con gradualità (%.3f, %.3f)" % [distance, amount, was, now]):
					break
				was = now
			near(was, 1.0, 1e-4, "%.1f m: fuori zona" % distance)
	await r.close()


func test_livelli_e_distanza() -> void:
	await _begin()
	for case: Array in [[OFF, 1.0, 1.0], [LIGHT, 0.6, 0.65], [NORMAL, 0.35, 0.35]]:
		r.app.settings.aim_assist = case[0]
		_ads(0, 0.0)
		near(_slowdown(0.0), case[1], 0.001, "livello %d senza mira" % case[0])
		_ads(0)
		near(_slowdown(0.0), case[2], 0.001, "livello %d in mira" % case[0])
	r.app.settings.aim_assist = NORMAL
	# 40 m per lo zoom, al massimo 100.
	for case: Array in [[0, 0.0, 40.0], [0, 1.0, 52.0], [1, 1.0, 44.0], [2, 0.0, 40.0], [2, 1.0, 100.0]]:
		_ads(case[0], case[1])
		enemy.pos.z = -(case[2] - 0.5)
		near(_slowdown(0.0), 0.35, 0.001, "arma %d, mira %.0f: attiva a %.1f m" % [case[0], case[1], -enemy.pos.z])
		enemy.pos.z = -(case[2] + 0.5)
		near(_slowdown(0.0), 1.0, 1e-4, "arma %d, mira %.0f: niente a %.1f m" % [case[0], case[1], -enemy.pos.z])
	# Cannocchiale: la zona è piccola quanto il corpo, non quanto lo schermo ingrandito.
	enemy.pos.z = -30.0
	_ads(2)
	near(_slowdown(0.58), 0.35, 0.002, "cannocchiale: pieno sul corpo")
	near(_slowdown(1.14), 1.0, 1e-4, "cannocchiale: niente a 1,14°")
	await r.close()


## Con la sola levetta destra.
func test_inseguimento() -> void:
	await _begin()
	_right_only()
	for case: Array in [[LIGHT, 0.45, 0.4], [NORMAL, 0.7, 0.7]]:
		r.app.settings.aim_assist = case[0]
		for ads: bool in [false, true]:
			for speed: float in [5.0, -5.0]:
				enemy.pos = Vector3(0, 0, -15)
				_ads(0, float(ads))
				_aim(0.0)
				near(_follow(speed, 5), case[2 if ads else 1], 0.01, "livello %d, mira %s, %.0f m/s" % [case[0], ads, speed])
	enemy.pos = Vector3(0, 0, -4)
	_ads(0, 0.0)
	for case: Array in [[LIGHT, 40.0], [NORMAL, 75.0]]:
		r.app.settings.aim_assist = case[0]
		enemy.pos.x = 0.0
		_aim(0.0)
		_follow(0.0)
		var from := pi.yaw
		enemy.pos.x = 0.2
		pi._process(DT)
		near(-rad_to_deg(pi.yaw - from) * cos(pi.pitch) / DT, case[1], 0.2, "livello %d: velocità massima" % case[0])
	enemy.pos = Vector3(0, 0, -15)
	for a: float in [0.0, 1.0, 2.0]:
		_aim(a)
		near(_follow(0.0), 0.0, 1e-6, "bersaglio fermo a %.0f°: la visuale non va verso di lui" % a)
	# Anche il proprio movimento sposta il bersaglio.
	_aim(0.0)
	_follow(0.0)
	var c := r.app.session.client
	var was := pi.yaw
	for i in 10:
		c.state.pos.x += 5.0 * DT
		c.previous_pos = c.state.pos
		pi._process(DT)
	near((pi.yaw - was) / atan(50.0 * DT / 15.0), 0.7, 0.01, "segue anche mentre mi sposto io")
	c.state.pos = Vector3.ZERO
	c.previous_pos = Vector3.ZERO
	# Ricomparsa e cambio di posa non sono movimento.
	_aim(0.0)
	_follow(0.0)
	var look := _look()
	enemy.pos.x = 0.2
	enemy.teleports = 1
	pi._process(DT)
	enemy.crouched = true
	pi._process(DT)
	r.state().crouched = true
	pi._process(DT)
	near(_look().distance_to(look), 0.0, 1e-6, "ricomparsa e accovacciamento: mira ferma")
	await r.close()


func test_levette_ferme() -> void:
	await _begin()
	r.axis(JOY_AXIS_LEFT_X, 0.14)
	_aim(0.5)
	var was := _look()
	_follow(6.0, 30)
	check(_look() == was, "a levette ferme, o nella zona morta, la mira non si muove")
	r.axis(JOY_AXIS_LEFT_X, 0.2)
	enemy.pos = Vector3(0, 0, -15)
	pi._assist.reset() # Il nemico è saltato indietro di 3 m.
	_aim(0.0)
	near(_follow(5.0, 5), 0.85, 0.01, "basta la levetta sinistra")
	r.app.settings.deadzone_left = 0.3
	_follow(5.0) # L'aggancio si spegne in 0,15 s.
	was = _look()
	_follow(5.0)
	check(_look() == was, "con la sua zona morta più ampia non basta più")
	r.app.settings.deadzone_left = 0.15
	r.axis(JOY_AXIS_LEFT_X, 1.0)
	enemy.pos = Vector3(0, 0, -15)
	for ads: bool in [false, true]:
		for side: float in [-6.0, 6.0]:
			_ads(0, float(ads))
			pi._assist.reset()
			_aim(side)
			was = _look()
			_follow(0.0, 30)
			check(_look() == was, "a 6°, mira %s: fuori dalla zona la visuale non ruota" % ads)
	# Lasciata la levetta mentre il nemico non c'è: quando ricompare la visuale è ferma.
	_aim(1.5)
	_follow(0.0)
	r.app.session.client._remotes = {}
	r.axis(JOY_AXIS_LEFT_X, 0.0)
	pi._process(DT)
	r.app.session.client._remotes = {5: [[0, enemy]]}
	was = _look()
	_follow(5.0, 30)
	check(_look() == was, "nemico ricomparso a levette ferme")
	enemy.pos = Vector3(0, 0, -15)
	_right_only()
	_ads(0, 0.0)
	pi._assist.reset()
	_aim(4.0)
	was = _look()
	_follow(1.0, 30)
	near(_look().distance_to(was), 0.0, 1e-6, "con la sola destra non ruota già a 4°")
	await r.close()


## Pareti, morti, protetti, propria morte e fine partita: ogni effetto cessa nello stesso fotogramma.
func test_mai() -> void:
	await _begin(15.0, [ArenaData.box("parete", Vector3(-5, 0, -10), Vector3(-1, 5, -9))])
	near(_slowdown(0.0), 0.35, 0.001, "in vista")
	enemy.pos = Vector3(-3, 0, -15)
	near(_slowdown(0.0), 1.0, 1e-4, "dietro una parete")
	_aim(0.0)
	var was := _look()
	_follow(0.5, 5)
	check(_look() == was, "dietro una parete non segue")
	enemy.pos = Vector3(0, 0, -15)
	var s := r.state()
	for case: Array in [[enemy, "dead"], [enemy, "protected"], [s, "dead"], [s, "frozen"], [enemy, ""]]:
		_aim(2.0)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		pi._assist._pull_wait = 0.0
		pi._process(DT)
		check(pi._assist._pull_id == 5 and pi._assist.target == 5, "richiamo in corso")
		if case[1] == "":
			enemy.pos = Vector3(-3.0, 0, -15)
			pi.yaw = atan(3.0 / 15.0)
		else:
			case[0].set(case[1], true)
			enemy.pos.x += 0.05
		was = _look()
		pi._process(DT)
		check(_look() == was and pi._assist.slow == 1.0 and pi._assist.target == 0, "'%s': tutto fermo nello stesso fotogramma" % case[1])
		near(_slowdown(0.0), 1.0, 1e-4, "'%s': non rallenta" % case[1])
		if case[1] != "":
			case[0].set(case[1], false)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		enemy.pos = Vector3(0, 0, -15)
		pi.sample()
	near(_slowdown(0.0), 0.35, 0.001, "di nuovo in vista")
	pi.sample()
	check(pi.sample().buttons == 0, "non spara mai da solo")
	await r.close()


## Premendo L2 la visuale si avvicina al busto, poco e una volta sola.
func test_richiamo() -> void:
	await _begin()
	r.axis(JOY_AXIS_LEFT_X, 0.0) # A levette ferme.
	var pull := func(degrees: float, fps := 60, seconds := 0.3) -> float:
		pi._assist._pull_wait = 0.0
		_aim(degrees)
		pi._process(DT)
		var from := pi.yaw
		r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		for i in roundi(seconds * fps):
			pi._process(1.0 / fps)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		return rad_to_deg(angle_difference(pi.yaw, from)) * cos(pi.pitch) # Angolo reale.
	for fps: int in [30, 60, 144]:
		near(pull.call(2.0, fps), 1.4, 0.01, "%d fps: il 70%% della distanza" % fps)
		near(pull.call(-2.0, fps), -1.4, 0.01, "%d fps: anche dall'altra parte" % fps)
		enemy.pos.z = -4.0
		near(pull.call(10.0, fps), 6.75, 0.01, "%d fps: al massimo 0,15 s a 45° al secondo" % fps)
		enemy.pos.z = -15.0
	near(pull.call(3.5), 0.0, 1e-6, "fuori dalla zona niente")
	near(pull.call(2.0, 60, DT), 0.75, 0.01, "un fotogramma: 45° al secondo")
	# Rilasciato, bersaglio perso, levetta contraria.
	pull.call(2.0, 60, DT)
	var was := _look()
	pi._process(DT)
	check(_look() == was, "L2 rilasciato: si ferma")
	pi._assist._pull_wait = 0.0
	_aim(2.0)
	r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	pi._process(DT)
	r.axis(JOY_AXIS_RIGHT_X, -0.3)
	pi._process(DT)
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	was = _look()
	pi._process(DT)
	check(_look() == was, "levetta destra dall'altra parte: si ferma")
	r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	# A raffica: uno per pressione, al massimo due al secondo.
	pi._assist._pull_wait = 0.0
	var starts := 0
	for i in 180:
		_aim(2.0)
		if i % 6 == 0:
			r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		elif i % 6 == 3:
			r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		var before := pi._assist._pull_wait
		pi._process(DT)
		starts += int(pi._assist._pull_wait > before)
	between(starts, 5, 6, "richiami in 3 secondi di pressioni a raffica")
	r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	pi._assist._pull_wait = 0.0
	r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	for i in 60:
		pi._process(DT)
	_aim(2.0)
	was = _look()
	for i in 60:
		pi._process(DT)
	check(_look() == was, "L2 tenuto: nessun secondo richiamo")
	r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	for case: Array in [["reload", 20], ["draw", 20], ["climb", PlayerState.Climb.VAULT], ["climb", PlayerState.Climb.UP]]:
		r.state().set(case[0], case[1])
		near(pull.call(2.0), 0.0, 1e-6, "%s %d: la mira non può iniziare" % case)
		# Premuto durante, finita la manovra con L2 ancora tenuto non parte; una nuova pressione sì.
		pi._assist._pull_wait = 0.0
		_aim(2.0)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		pi._process(DT)
		r.state().set(case[0], 0)
		was = _look()
		for i in 20:
			pi._process(DT)
		check(_look() == was, "%s %d: finita, con L2 tenuto non parte" % case)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		near(pull.call(2.0), 1.4, 0.01, "%s %d: finita, riparte ripremendo" % case)
		# Se comincia a richiamo in corso lo interrompe, e non riprende.
		pi._assist._pull_wait = 0.0
		_aim(2.0)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		pi._process(DT)
		check(pi._assist._pull_id == 5, "%s %d: richiamo in corso" % case)
		r.state().set(case[0], case[1])
		was = _look()
		pi._process(DT)
		r.state().set(case[0], 0)
		pi._process(DT)
		check(_look() == was, "%s %d: interrompe il richiamo" % case)
		r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	for level: AimAssist.Level in [OFF, LIGHT]:
		r.app.settings.aim_assist = level
		near(pull.call(2.0), 0.0, 1e-6, "livello %d: niente richiamo" % level)
	await r.close()


## A fondo corsa vince la levetta: si esce subito da ogni bersaglio, con ogni arma.
func test_la_levetta_vince() -> void:
	await _begin()
	near(_slowdown(0.0, 0.15 + 0.85 * 0.74), 0.35, 0.002, "fino al 75% rallentamento pieno")
	between(_slowdown(0.0, 0.15 + 0.85 * 0.82), 0.45, 0.6, "passaggio graduale")
	near(_slowdown(0.0, 0.15 + 0.85 * 0.91), 0.7, 0.002, "oltre il 90% almeno il 70% della velocità")
	for weapon in 3:
		for ads: bool in [false, true]:
			for fps: int in [30, 60, 144]:
				_ads(weapon, float(ads))
				pi._assist.reset()
				_aim(0.0)
				pi._process(DT)
				r.axis(JOY_AXIS_RIGHT_X, 1.0)
				var time := 0.0
				while pi._assist.target != 0 and time < 1.0:
					pi._process(1.0 / fps)
					time += 1.0 / fps
				pi._process(1.0 / fps)
				check(pi._assist.slow == 1.0 and time <= 0.2, "arma %d, mira %s, %d fps: fuori in %.3f s" % [weapon, ads, fps, time])
				r.axis(JOY_AXIS_RIGHT_X, 0.0)
	# Bersaglio che va dall'altra parte: a fondo corsa l'inseguimento non trattiene la levetta.
	_right_only()
	_ads(0, 0.0)
	for case: Array in [[1.0, true], [HALF, false]]:
		enemy.pos = Vector3(0, 0, -15)
		_aim(0.0)
		_follow(0.0)
		var from := pi.yaw
		r.axis(JOY_AXIS_RIGHT_X, case[0])
		enemy.pos.x -= 8.0 * DT
		pi._process(DT)
		r.axis(JOY_AXIS_RIGHT_X, TOUCH)
		var x: float = (case[0] - 0.15) / 0.85
		var alone := deg_to_rad(180.0 * x * x) * DT * pi._assist.slow
		check((from - pi.yaw > alone - 1e-6) == case[1], "corsa %.2f: l'inseguimento %s" % [x, "non si oppone" if case[1] else "si sente"])
	await r.close()


## Due nemici che si incrociano o stanno vicini: al massimo un cambio e nessuno scatto.
func test_due_nemici() -> void:
	await _begin()
	var other := _enemy(6, Vector3(0, 0, -15))
	r.app.session.client._remotes[6] = [[0, other]]
	# 4 m/s a 15 m sono 15,3° al secondo.
	for case: Array in [[30, false], [60, false], [144, false], [30, true], [60, true], [144, true]]:
		var fps: int = case[0]
		var most := 15.3 * 0.85 + 20.0 if case[1] else 11.5
		r.axis(JOY_AXIS_LEFT_X, float(case[1]))
		r.axis(JOY_AXIS_RIGHT_X, 0.0 if case[1] else TOUCH)
		pi._assist.reset()
		enemy.pos.x = -2.0
		_aim(0.0)
		var changes := 0
		var was_target := 5
		var jump := 0.0
		for i in fps:
			var t := float(i) / fps
			enemy.pos.x = -2.0 + 4.0 * t
			other.pos.x = 2.0 - 4.0 * t
			var from := pi.yaw
			pi._process(1.0 / fps)
			jump = maxf(jump, absf(rad_to_deg(angle_difference(from, pi.yaw))) * fps)
			var now := pi._assist.target
			if now != 0 and now != was_target:
				changes += 1
				was_target = now
		check(changes <= 1, "%s: incrocio, %d cambi" % [case, changes])
		check(jump < most, "%s: nessuno scatto (%.1f°/s)" % [case, jump])
	# Fermi e vicini, con il mirino che trema tra i due.
	enemy.pos.x = -0.5
	other.pos.x = 0.5
	pi._assist.reset()
	_aim(-1.9)
	pi._process(DT)
	var first := pi._assist.target
	for i in 300:
		_aim(-1.9 + 0.25 * sin(i * 1.7))
		pi._process(DT)
		if not check(pi._assist.target == first, "mirino tra due nemici: non si alterna"):
			break
	# Spostandosi davvero sull'altro si cambia dopo 0,1 s, con l'inseguimento che rientra piano.
	var from_id := first
	enemy.pos.x = -0.5
	_aim(0.0 if first == 6 else -3.6)
	var frames := 0
	while pi._assist.target == from_id and frames < 60:
		pi._process(DT)
		frames += 1
	between(frames, 1, 7, "fotogrammi per cambiare bersaglio")
	check(pi._assist.target == 11 - from_id, "nuovo bersaglio")
	await r.close()


## Fotogrammi al secondo: stesse rotazioni, da fuori la zona a fuori dall'altra parte.
func test_indipendenza_dai_fotogrammi() -> void:
	await _begin()
	for case: Array in [[HALF, 0.0], [0.6, 5.0], [0.9, -5.0], [1.0, 5.0], [0.0, 0.0], [0.0, 5.0], [0.0, -5.0]]:
		for weapon: Array in [[0, 0.0], [0, 1.0], [2, 1.0]]:
			var turned := []
			for fps: int in [30, 60, 144]:
				_ads(weapon[0], weapon[1])
				pi._assist.reset()
				enemy.pos.x = 0.0
				_aim(4.0)
				var from := pi.yaw
				r.axis(JOY_AXIS_RIGHT_X, case[0])
				for i in roundi(fps * 0.5):
					enemy.pos.x = case[1] * (i + 1) / fps
					pi._process(1.0 / fps)
				r.axis(JOY_AXIS_RIGHT_X, 0.0)
				turned.append(-rad_to_deg(angle_difference(from, pi.yaw)))
			for k: int in [0, 2]:
				near(turned[k], turned[1], maxf(absf(turned[1]) * 0.03, 0.15), "levetta %.2f, bersaglio %.0f m/s, arma %s: %s" % [case[0], case[1], weapon, turned])
	await r.close()


## Vicino al bersaglio la visuale è liscia: nessuna oscillazione a bersaglio fermo, nessun
## fotogramma che torna indietro mentre si muove in modo regolare.
func test_nessun_tremolio() -> void:
	await _begin()
	for fps: int in [30, 60, 144]:
		for ads: bool in [false, true]:
			_ads(0, float(ads))
			enemy.pos.x = 0.0
			_aim(0.3)
			_follow(0.0)
			var last := 0.0
			var worst := 0.0
			for i in fps:
				enemy.pos.x += 3.0 / fps
				var from := pi.yaw
				pi._process(1.0 / fps)
				var speed := -rad_to_deg(angle_difference(from, pi.yaw)) * fps
				check(speed >= 0.0, "%d fps: mai all'indietro" % fps)
				if i > 0:
					worst = maxf(worst, absf(speed - last))
				last = speed
			check(worst < 120.0 / fps, "%d fps, mira %s: velocità continua (salto %.2f°/s)" % [fps, ads, worst])
	await r.close()


func test_mouse_e_tastiera() -> void:
	await _begin()
	pi._process(DT)
	# Rumore, clic e rotella non contano.
	for i in 120:
		r.mouse(Vector2(1 + i % 3, 0) * (1 if i % 2 else -1))
		if i % 10 == 0:
			r.click(MOUSE_BUTTON_LEFT, true)
			r.click(MOUSE_BUTTON_LEFT, false)
			r.wheel(MOUSE_BUTTON_WHEEL_DOWN)
		pi._process(DT)
		if not check(pi._on_pad and pi._assist.target == 5, "rumore del mouse, fotogramma %d: resta attiva" % i):
			break
	pi._wanted = 0
	for i in 60: # Lento: 0,5 pixel a fotogramma.
		r.mouse(Vector2(0.5, 0))
		pi._process(DT)
	check(pi._on_pad, "scorrimento lentissimo: resta attiva")
	for case: Array in [["mouse", func() -> void: r.mouse(Vector2(12, 0))],
			["mouse in più fotogrammi", func() -> void:
				for i in 6:
					r.mouse(Vector2(2, 0))
					pi._process(DT)],
			["tasto", func() -> void:
				r.key(KEY_E, true)
				r.key(KEY_E, false)]]:
		pi._mouse_trail.clear()
		near(_slowdown(0.0), 0.35, 0.001, "%s: prima attiva" % case[0])
		case[1].call()
		near(_slowdown(0.0), 1.0, 1e-4, "%s: si spegne subito" % case[0])
		r.axis(JOY_AXIS_LEFT_X, 1.0)
		r.button(JOY_BUTTON_X, true)
		r.button(JOY_BUTTON_X, false)
		pi._process(0.4)
		near(_slowdown(0.0), 1.0, 1e-4, "%s: dopo 0,4 s è ancora spenta" % case[0])
		pi._process(0.15)
	near(_slowdown(0.0), 0.35, 0.001, "dopo 0,5 s la levetta tenuta la riaccende")
	r.key(KEY_E, true)
	pi._process(1.0)
	near(_slowdown(0.0), 1.0, 1e-4, "con un tasto tenuto, anche senza azione, resta spenta")
	r.key(KEY_E, false)
	# Con la sola deriva non torna: serve il maggiore tra zona morta e 0,25.
	r.axis(JOY_AXIS_LEFT_X, 0.24)
	r.mouse(Vector2(30, 0))
	pi._process(1.0)
	check(not pi._on_pad, "deriva di 0,24: non riaccende")
	r.axis(JOY_AXIS_LEFT_X, 0.26)
	pi._process(DT)
	check(pi._on_pad, "0,26 riaccende")
	r.app.settings.deadzone_left = 0.4
	r.mouse(Vector2(30, 0))
	pi._process(1.0)
	check(not pi._on_pad, "dentro una zona morta più ampia non riaccende")
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	pi._process(DT)
	check(pi._on_pad, "un grilletto riaccende")
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await r.close()


## Voce spenta: gli stessi input danno gli stessi comandi che si avrebbero senza nemici.
func test_disattivato() -> void:
	await _begin()
	var runs := []
	for mode: String in ["spento", "senza nemici", "acceso"]:
		r.app.settings.aim_assist = AimAssist.Level.OFF if mode == "spento" else AimAssist.Level.NORMAL
		enemy.pos = Vector3(0, 0, -20)
		pi._assist.reset()
		_aim(0.0)
		r.app.session.client._remotes = {} if mode == "senza nemici" else {5: [[0, enemy]]}
		var out := []
		for i in 90:
			enemy.pos.x += 4.0 * DT
			r.axis(JOY_AXIS_RIGHT_X, 0.4 * sin(i * 0.2))
			r.axis(JOY_AXIS_RIGHT_Y, 0.3 * cos(i * 0.15))
			pi._process(DT)
			var c := pi.sample()
			out.append([c.yaw, c.pitch, c.move_x, c.move_y, c.buttons, c.weapon])
		runs.append(out)
	check(runs[0] == runs[1], "spento: comandi identici a quelli senza questa funzione")
	check(runs[0] != runs[2], "acceso: qualcosa cambia")
	r.axis(JOY_AXIS_RIGHT_Y, 0.0)
	await r.close()


## Partita vera: il nemico corre, il server riceve uno sguardo normale e i colpi non cambiano regole.
func test_in_partita() -> void:
	r = AppRig.new(tree)
	r.app.settings.aim_assist = AimAssist.Level.NORMAL
	await r.solo(1)
	pi = r.app.player_input
	pi._hands_off = INF
	var server := r.app.session.server
	var me: PlayerState = server.players[r.app.session.client.id].state
	var bot: GameServer.Player = server.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot())[0]
	me.respawn(Vector3(-20, 0.01, 17))
	bot.state.respawn(Vector3(-8, 0.01, 17))
	bot.protection = 0
	await r.frames(20)
	var d := bot.state.pos - me.pos
	pi.yaw = atan2(-d.x, -d.z)
	pi.pitch = 0.0
	r.axis(JOY_AXIS_LEFT_Y, -0.3)
	await r.frames(10)
	check(pi._assist.target == bot.id, "nemico mostrato riconosciuto")
	check(pi._assist.slow < 0.99, "levetta rallentata in partita (%.2f)" % pi._assist.slow)
	var c: PlayerCmd = server.players[r.app.session.client.id].last_cmd
	near(angle_difference(c.yaw_rad(), pi.yaw), 0.0, 0.02, "al server arriva solo lo sguardo")
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	await r.close()


## La richiesta del committente, con l'app vera e soli eventi del pad: senza L2 e senza toccare la
## destra, spostandosi a destra e a sinistra il mirino resta su un nemico che si muove. In ogni stato.
func test_spostamento_in_partita() -> void:
	r = AppRig.new(tree)
	await r.solo(1)
	pi = r.app.player_input
	pi._hands_off = INF
	var client := r.app.session.client
	var server := r.app.session.server
	var me: PlayerState = server.players[client.id].state
	var bot: GameServer.Player = server.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot())[0]
	var on := {}
	for level: AimAssist.Level in [OFF, NORMAL]:
		r.app.settings.aim_assist = level
		me.respawn(Vector3(-20, 0.01, 17))
		bot.state.respawn(Vector3(-8, 0.01, 17))
		await r.frames(30)
		var d := client.remote_view(bot.id, client.render_tick()).pos - r.state().pos
		pi.yaw = atan2(-d.x, -d.z)
		pi.pitch = atan2(1.0 - EYE, Vector2(d.x, d.z).length())
		var hits := 0
		var states := {}
		for i in 360:
			r.axis(JOY_AXIS_LEFT_X, 1.0 if (i + 20) / 40 % 2 else -1.0)
			if i % 90 == 45:
				r.tap(JOY_BUTTON_A)
			bot.hp = 100
			bot.protection = 0
			server.players[client.id].hp = 100
			bot.state.pos = Vector3(-8, 0.01, 17.0 + _sway(i * DT, 3.0, 0.9)) # Il bersaglio lo muove la prova.
			bot.state.vel = Vector3.ZERO
			await tree.process_frame
			await tree.physics_frame
			var v := client.remote_view(bot.id, client.render_tick())
			if v != null:
				hits += int(HitZones.hit(r.state().eyes(client.cfg), AimAssist._direction(_look()), v.pos, v.low(), client.cfg).x < INF)
			states[r.state().mode] = true
		on[level] = hits / 3.6
		check(states.size() > 1, "provata a terra e in aria")
		r.axis(JOY_AXIS_LEFT_X, 0.0)
	note("senza L2, levetta destra ferma: sul bersaglio %.0f%% del tempo, con Spenta %.0f%%" % [on[NORMAL], on[OFF]])
	check(on[NORMAL] >= 60.0 and on[NORMAL] >= on[OFF] + 25.0, "in partita si sente senza L2")
	await r.close()


## R24 con la mira assistita: rete disturbata, bersaglio in corsa e il giocatore simulato con il
## pad. Ciò che il suo schermo dà a segno lo conferma il server.
func test_r24_con_mira_assistita() -> void:
	var lan := Lan.new()
	for i in 2:
		lan.join(100.0, 10.0, 0.02)
		lan.ends[i].up.rng.seed = 300 + i
		lan.ends[i].down.rng.seed = 350 + i
	lan.server.cfg.kills_to_win = 1000
	lan.run(60)
	var a := lan.clients[0]
	var b := lan.clients[1]
	pi = PlayerInput.new()
	pi.settings = Settings.new()
	pi.client = a
	pi.enabled = true
	var move := func(axis: JoyAxis, value: float) -> void:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = value
		pi._input(e)
	var predicted := {}
	var confirmed := {}
	a.fired.connect(func(shot: Shot) -> void:
		for o in a.trace(shot, roundf(a.shown * 8.0) / 8.0):
			if o.kind == GameClient.Impact.PLAYER:
				predicted[shot.number] = true)
	a.hit_confirmed.connect(func(h: Protocol.Hit) -> void: confirmed[h.number] = true)
	lan.player(a).state.pos = Vector3(0, 0.01, 6)
	lan.player(b).state.pos = Vector3(0, 0.01, -2)
	var player := PadPlayer.new(5)
	var helped := [0]
	var ticks := [0]
	lan.run(3600, func(k: int, c: GameClient) -> PlayerCmd:
		if k == 1:
			var side := 1.0 if ticks[0] / 90 % 2 else -1.0
			return PlayerCmd.make(Vector2(side, 0), 0.0, 0.0, 0)
		ticks[0] += 1
		var s := c.state
		var v := c.remote_view(b.id, c.render_tick())
		var look := Vector2(pi.yaw + deg_to_rad(s.recoil.x), pi.pitch + deg_to_rad(s.recoil.y))
		var stick := player.stick(s.eyes(c.cfg), v.pos + HitZones.chest(v.low(), c.cfg), look, Vector2(180.0, 126.0) / pi.zoom(), 0.15)
		move.call(JOY_AXIS_RIGHT_X, stick.x)
		move.call(JOY_AXIS_RIGHT_Y, stick.y)
		move.call(JOY_AXIS_TRIGGER_LEFT, 1.0)
		move.call(JOY_AXIS_TRIGGER_RIGHT, float(ticks[0] % 47 < 30))
		pi._process(DT)
		c.shown = c.render_tick(Engine.get_physics_interpolation_fraction())
		helped[0] += int(pi._assist.target == b.id)
		return pi.sample(),
		func() -> void: lan.player(b).hp = 100)
	lan.run(60)
	var good := predicted.keys().filter(func(n: int) -> bool: return confirmed.has(n)).size()
	note("confermati %d colpi su %d; bersaglio agganciato per il %d%% del tempo" % [good, predicted.size(), helped[0] / 36])
	check(helped[0] > 1000 and predicted.size() > 80, "mira assistita in uso")
	check(good >= predicted.size() * 0.95, "colpi confermati")
	pi.free()
	lan.close()


# --- Prova di efficacia ---

## Il nemico va e viene di lato: 5 m/s, un secondo per verso.
func _strafe(t: float) -> float:
	return pingpong(t * 5.0, 5.0) - 2.5


## Percentuale di colpi a segno del giocatore simulato, con la simulazione vera dell'arma.
## `walk`: va e viene di lato con la sinistra, 0,7 s per verso. `still`: levetta destra ferma,
## ripartendo dal busto ogni 2 secondi.
func _accuracy(level: AimAssist.Level, weapon: int, distance: float, ads: bool, wanted: int, fps := 60, walk := false, still := false) -> float:
	var c := r.app.session.client
	var s := c.state
	var w := c.cfg.weapons[weapon]
	r.app.settings.aim_assist = level
	r.app.settings.reset_controller()
	r.app.settings.aim_assist = level
	s.respawn(Vector3(0, 0.002, 0))
	s.id = 1
	s.shots = 0
	s.mode = PlayerState.Mode.GROUND
	s.weapon = weapon
	c.previous_pos = s.pos
	pi.release_all()
	pi._assist.reset()
	pi._on_pad = true
	enemy.pos = Vector3(_strafe(0.0), 0, -distance)
	_aim(0.0)
	var last := s.pos
	var player := PadPlayer.new(1234)
	var hits := 0
	var fired := 0
	var frame := 720 / fps # Tempo in 720esimi: contiene fotogrammi e passi interi.
	var at := 0
	if ads:
		r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	while fired < wanted:
		at += 1
		if at % frame == 0:
			enemy.pos.x = _strafe(at / 720.0)
			# Gli occhi si muovono a ogni fotogramma, tra un passo e l'altro, come nel gioco.
			c.visual_offset = (last - s.pos) * (1.0 - ((at - 1) % 12 + 1) / 12.0)
			pi._process(1.0 / fps)
		if at % 12 != 0:
			continue
		var tick := at / 12
		if walk:
			r.axis(JOY_AXIS_LEFT_X, 1.0 if (tick + 21) / 42 % 2 else -1.0) # Parte da metà: resta attorno allo zero.
		if still:
			if tick % 120 == 0:
				pi.yaw = atan2(s.pos.x - enemy.pos.x, distance + s.pos.z) - deg_to_rad(s.recoil.x)
				pi.pitch = atan2(1.0 - s.eyes(c.cfg).y, distance) - deg_to_rad(s.recoil.y)
		else:
			var look := Vector2(pi.yaw + deg_to_rad(s.recoil.x), pi.pitch + deg_to_rad(s.recoil.y))
			var stick := player.stick(s.eyes(c.cfg), Vector3(_strafe(at / 720.0), 1.0, -distance), look, Vector2(180.0, 126.0) / pi.zoom(), 0.15)
			r.axis(JOY_AXIS_RIGHT_X, stick.x)
			r.axis(JOY_AXIS_RIGHT_Y, stick.y)
		# Raffiche di mezzo secondo, fuori tempo rispetto al bersaglio; le armi a colpo singolo sparano appena pronte.
		if tick > 30:
			r.axis(JOY_AXIS_TRIGGER_RIGHT, float(tick % 47 < 30 if w.automatic else tick % 4 < 2))
		last = s.pos
		s.used = 0 # Senza ricariche: conta la mira.
		c.sim.step(s, pi.sample())
		s.pos.z = 0.0 # Girandosi si avanza un poco: la distanza della prova non deve cambiare.
		c.previous_pos = s.pos
		var shot := c.sim.shot
		if shot == null:
			continue
		fired += 1
		for k in w.pellets:
			if HitZones.hit(shot.origin, shot.direction(k), enemy.pos, false, c.cfg).x < INF:
				hits += 1
	for a: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		r.axis(a, 0.0)
	c.visual_offset = Vector3.ZERO
	return 100.0 * hits / (fired * w.pellets)


func test_efficacia() -> void:
	await _begin()
	for case: Array in [["in mira a 15 m", 15.0, true], ["senza mira a 8 m", 8.0, false]]:
		var stood := 0.0
		for walk: bool in [false, true]:
			var title := "%s, %s" % [case[0], "in movimento" if walk else "da fermo"]
			var off := _accuracy(OFF, 0, case[1], case[2], 2000, 60, walk)
			var light := _accuracy(LIGHT, 0, case[1], case[2], 2000, 60, walk)
			var normal := _accuracy(NORMAL, 0, case[1], case[2], 2000, 60, walk)
			note("%s: spenta %.1f%%, leggera %.1f%%, normale %.1f%%" % [title, off, light, normal])
			between(off, 20.0, 40.0, "%s: taratura con mira assistita spenta" % title)
			check(normal >= off + 15.0 and normal >= off * 1.4, "%s: normale aiuta davvero" % title)
			check(normal <= 75.0, "%s: normale non mira da sola" % title)
			check(light >= off + 5.0 and light < normal, "%s: leggera sta in mezzo" % title)
			if walk:
				check(normal >= stood - 2.0, "%s: spostarsi non peggiora" % title)
			stood = normal
	await r.close()


const LIMITS := [["in mira a 15 m", 0, 15.0, true, 1000], ["senza mira a 8 m", 0, 8.0, false, 1000],
		["precisione a 30 m", 2, 30.0, true, 500], ["pompa a 6 m", 1, 6.0, false, 500]]


func test_efficacia_limiti() -> void:
	await _begin()
	for case: Array in LIMITS:
		var still := _accuracy(NORMAL, case[1], case[2], case[3], case[4], 60, true, true)
		note("%s, levetta destra ferma: %.1f%%" % [case[0], still])
		check(still <= 80.0, "%s: non mira da sola" % case[0])
	for case: Array in LIMITS.slice(2):
		for walk: bool in [false, true]:
			var off := _accuracy(OFF, case[1], case[2], case[3], case[4], 60, walk)
			var normal := _accuracy(NORMAL, case[1], case[2], case[3], case[4], 60, walk)
			note("%s, in movimento %s: spenta %.1f%%, normale %.1f%%" % [case[0], walk, off, normal])
			check(normal >= off, "%s, in movimento %s: non peggiora" % [case[0], walk])
	await r.close()


func test_efficacia_fotogrammi() -> void:
	await _begin()
	for case: Array in [["in mira a 15 m", 15.0, true], ["senza mira a 8 m", 8.0, false]]:
		for walk: bool in [false, true]:
			var out := []
			for fps: int in [30, 60, 144]:
				out.append(_accuracy(NORMAL, 0, case[1], case[2], 2000, fps, walk))
			note("%s, in movimento %s, normale a 30, 60 e 144 fps: %.1f%%, %.1f%%, %.1f%%" % ([case[0], walk] + out))
			check(out.max() - out.min() <= 5.0, "%s, in movimento %s: uguale a ogni ritmo" % [case[0], walk])
	await r.close()


# --- Prova di spostamento: levetta destra sempre ferma ---

## Va e viene attorno allo zero, `period` secondi per verso.
func _sway(t: float, speed: float, period: float) -> float:
	return speed * (pingpong(t + period * 0.5, period) - period * 0.5)


## Percentuale di 6 secondi con il mirino su una zona colpibile, spostandosi a destra e a sinistra.
func _on_target(level: AimAssist.Level, mine: float, his: float, distance: float, offset: float, ads: bool, fps := 60) -> float:
	var c := r.app.session.client
	r.app.settings.aim_assist = level
	pi.release_all()
	pi._assist.reset()
	pi._assist._pull_wait = 0.0
	c.state.pos = Vector3.ZERO
	c.previous_pos = Vector3.ZERO
	enemy.pos = Vector3(0, 0, -distance)
	_ads(0, float(ads))
	_aim(offset)
	r.axis(JOY_AXIS_TRIGGER_LEFT, float(ads))
	var on := 0
	for i in 6 * fps:
		var t := float(i + 1) / fps
		c.state.pos.x = _sway(t, mine, 1.0)
		c.previous_pos = c.state.pos
		enemy.pos.x = _sway(t, his, 0.7)
		r.axis(JOY_AXIS_LEFT_X, -1.0 if fposmod(t, 2.0) > 0.5 and fposmod(t, 2.0) <= 1.5 else 1.0)
		pi._process(1.0 / fps)
		on += int(HitZones.hit(c.state.pos + Vector3(0, EYE, 0), AimAssist._direction(_look()), enemy.pos, false, c.cfg).x < INF)
	r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	return 100.0 * on / (6 * fps)


## Un valore per ogni nemico (fermo o no), distanza e partenza.
func _strafe_runs(level: AimAssist.Level, mine: float, offsets: Array, ads: bool, fps := 60) -> Array[float]:
	var out: Array[float] = []
	for his: float in [0.0, 5.0]:
		for distance: float in [5.0, 10.0, 15.0, 25.0]:
			for offset: float in offsets:
				out.append(_on_target(level, mine, his, distance, offset, ads, fps))
	return out


static func _mean(values: Array) -> float:
	return values.reduce(func(a: float, b: float) -> float: return a + b) / values.size()


func test_spostamento() -> void:
	await _begin()
	var all := {false: [], true: []}
	for mine: float in [5.0, 7.5]:
		for offsets: Array in [[0.0, 2.0], [4.0]]:
			var runs := {}
			for ads: bool in [false, true]:
				runs[ads] = _strafe_runs(NORMAL, mine, offsets, ads)
				all[ads] += runs[ads]
				note("%.1f m/s, partenza %s°, L2 %s: media %.0f%%, minimo %.0f%%, massimo %.0f%%" % [mine, offsets, ads, _mean(runs[ads]), runs[ads].min(), runs[ads].max()])
				if offsets[0] == 4.0:
					check(mine > 5.0 or runs[ads].min() >= 50.0, "partenza a 4°: minimo")
				elif mine > 5.0:
					check(_mean(runs[ads]) >= 55.0, "di corsa: media")
				elif not ads:
					check(_mean(runs[ads]) >= 75.0 and runs[ads].min() >= 60.0, "senza L2 resta sul bersaglio")
					check(_mean(runs[ads]) <= 95.0, "senza L2 non mira da sola")
			for i: int in runs[false].size():
				check(absf(runs[false][i] - runs[true][i]) <= 15.0, "%.1f m/s, partenza %s°, caso %d: con e senza L2 %.0f%% e %.0f%%" % [mine, offsets, i, runs[true][i], runs[false][i]])
	check(absf(_mean(all[false]) - _mean(all[true])) <= 5.0, "stessa evidenza con e senza L2")
	await r.close()


func test_spostamento_livelli_e_fotogrammi() -> void:
	await _begin()
	var means := {}
	for level: AimAssist.Level in [LIGHT, NORMAL]:
		means[level] = []
		for fps: int in [30, 60, 144]:
			var runs := []
			for ads: bool in [false, true]:
				for mine: float in [5.0, 7.5]:
					runs += _strafe_runs(level, mine, [0.0, 2.0], ads, fps)
			means[level].append(_mean(runs))
		note("livello %d a 30, 60 e 144 fps: %.0f%%, %.0f%%, %.0f%%" % ([level] + means[level]))
		check(means[level].max() - means[level].min() <= 5.0, "livello %d: uguale a ogni ritmo" % level)
	check(means[LIGHT][1] >= 25.0 and means[LIGHT][1] <= means[NORMAL][1] - 20.0, "leggera: si sente, ma meno")
	await r.close()


## Nemico fermo: la visuale va piano verso il busto e si ferma lì, senza superarlo né vibrare.
func test_correzione() -> void:
	await _begin()
	for case: Array in [[LIGHT, 12.0], [NORMAL, 20.0]]:
		r.app.settings.aim_assist = case[0]
		for ads: bool in [false, true]:
			for fps: int in [30, 60, 144]:
				for distance: float in [1.5, 5.0, 15.0, 40.0]:
					for side: float in [-3.0, 3.0]:
						enemy.pos.z = -distance
						_ads(0, float(ads))
						pi._assist.reset()
						_aim(side)
						var goal := pi.yaw - deg_to_rad(side)
						var last := absf(side)
						var speed := 0.0
						var top := 0.0
						var jerk := 0.0
						var fine := true
						for i in 3 * fps:
							pi._process(1.0 / fps)
							var away := rad_to_deg(pi.yaw - goal) * signf(side)
							fine = fine and away <= last + 1e-4 and away >= -1e-4
							jerk = maxf(jerk, absf((last - away) * fps - speed) * fps)
							speed = (last - away) * fps
							top = maxf(top, speed * cos(pi.pitch))
							last = away
						var title := "livello %d, mira %s, %d fps, %.1f m, da %.0f°" % [case[0], ads, fps, distance, side]
						check(fine, "%s: mai indietro né oltre il busto" % title)
						check(top <= case[1] + 0.05, "%s: %.1f°/s" % [title, top])
						check(jerk < 450.0, "%s: velocità senza scatti (%.0f°/s²)" % [title, jerk])
	enemy.pos.z = -15.0
	r.app.settings.aim_assist = NORMAL
	# Di lato, solo avanti e in diagonale: conta la levetta, non lo spostamento.
	var tops := []
	for left: Vector2 in [Vector2(1, 0), Vector2(0, -1), Vector2(0.7, 0.7)]:
		r.axis(JOY_AXIS_LEFT_X, left.x)
		r.axis(JOY_AXIS_LEFT_Y, left.y)
		pi._assist.reset()
		_aim(3.0)
		var goal := pi.yaw - deg_to_rad(3.0)
		var top := 0.0
		for i in 60:
			var was := pi.yaw
			pi._process(DT)
			top = maxf(top, rad_to_deg(absf(pi.yaw - was)) / DT)
		tops.append(top)
		if left.y == 0.0:
			check(rad_to_deg(pi.yaw - goal) < 1.2, "da 3° dopo un secondo resta a %.2f°" % rad_to_deg(pi.yaw - goal))
	between(tops[1] / tops[0], 0.3, 0.6, "solo avanti")
	between(tops[2], tops[1], tops[0], "in diagonale")
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	r.axis(JOY_AXIS_LEFT_X, 1.0)
	# Chi mira alla testa non viene tirato giù; da sotto si sale al busto, da sopra si scende alla testa.
	var chest := atan2(1.0 - EYE, 15.0)
	for case: Array in [[atan2(1.55 - EYE, 15.0), 0.0], [chest - deg_to_rad(2.0), 1.0], [chest + deg_to_rad(4.5), -1.0]]:
		_aim(0.0)
		pi.pitch = case[0]
		pi._assist.reset()
		for i in 120:
			pi._process(DT)
		check(signf(roundf(rad_to_deg(pi.pitch - case[0]) * 100.0)) == case[1], "altezza %.1f°: %.2f°" % [rad_to_deg(case[0]), rad_to_deg(pi.pitch - case[0])])
	await r.close()


## La sinistra parte, cambia verso passando per il centro e si ferma: nessun salto, e l'aggancio
## resta attivo nell'inversione. Fermandosi si spegne entro 0,15 s.
func test_inversione() -> void:
	await _begin()
	for fps: int in [30, 60, 144]:
		for centre: float in [0.0, 0.035, 0.07]: # Quanto la levetta resta nella zona morta.
			enemy.pos.x = 0.0
			_aim(0.0)
			pi._assist.reset()
			var last := 0.0
			var jump := 0.0
			var slowest := INF
			var speeds := []
			for i in fps:
				var t := float(i) / fps
				enemy.pos.x += 5.0 / fps
				r.axis(JOY_AXIS_LEFT_X, 1.0 if t < 0.4 else (0.05 if t < 0.4 + centre else (-1.0 if t < 0.8 else 0.0)))
				var was := pi.yaw
				pi._process(1.0 / fps)
				var speed := rad_to_deg(was - pi.yaw) * fps
				jump = maxf(jump, absf(speed - last) * fps)
				last = speed
				if t > 0.3 and t < 0.8:
					slowest = minf(slowest, speed)
				if t > 0.96:
					speeds.append(speed)
			check(jump < 500.0, "%d fps, %.3f s al centro: nessun salto (%.0f°/s²)" % [fps, centre, jump])
			check(slowest > 11.0, "%d fps, %.3f s al centro: resta attivo (%.1f°/s)" % [fps, centre, slowest])
			check(speeds.all(func(v: float) -> bool: return v == 0.0), "%d fps: a levette ferme non ruota" % fps)
	await r.close()


## Nemico vicino che corre a sinistra mentre ci si sposta: con la destra spinta poco verso destra la
## visuale non va a sinistra, e gira almeno quanto la levetta rallentata. Dalla sua parte aiuta come prima.
func test_destra_lieve_contro_nemico_in_corsa() -> void:
	await _begin()
	var c := r.app.session.client
	for level: AimAssist.Level in [LIGHT, NORMAL]:
		r.app.settings.aim_assist = level
		for ads: bool in [false, true]:
			for fps: int in [30, 60, 144]:
				for stick: float in [0.3, 0.4, 0.5]:
					var turned := {}
					for side: float in [1.0, -1.0]: # Contro il nemico, con il nemico.
						enemy.pos = Vector3(0, 0, -5)
						c.state.pos = Vector3.ZERO
						c.previous_pos = Vector3.ZERO
						_ads(0, float(ads))
						r.axis(JOY_AXIS_RIGHT_X, 0.0)
						pi._assist.reset()
						_aim(0.0)
						_follow(0.0)
						var from := pi.yaw
						var back := 0.0
						r.axis(JOY_AXIS_RIGHT_X, stick * side)
						for i in fps / 2:
							r.axis(JOY_AXIS_LEFT_X, 1.0 if i * 5 / fps % 2 else -1.0)
							c.state.pos.x += (5.0 if i * 5 / fps % 2 else -5.0) / fps
							c.previous_pos = c.state.pos
							enemy.pos.x -= 5.0 / fps
							pi._process(1.0 / fps)
							back = maxf(back, rad_to_deg(pi.yaw - from) * side)
						turned[side] = rad_to_deg(from - pi.yaw) * side
						if side > 0.0:
							check(back <= 0.5, "livello %d, L2 %s, %d fps, levetta %.1f: va al contrario di %.1f°" % [level, ads, fps, stick, back])
					check(turned[-1.0] > turned[1.0] + 5.0, "livello %d, L2 %s, levetta %.1f: nel verso del nemico aiuta" % [level, ads, stick])
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	await r.close()


## Camminando solo avanti accanto a un nemico il percorso si piega poco: il proprio moto non si segue.
func test_solo_avanti() -> void:
	await _begin()
	var s := r.state()
	r.axis(JOY_AXIS_LEFT_X, 0.0)
	r.axis(JOY_AXIS_LEFT_Y, -1.0)
	for speed: float in [5.0, 7.5]:
		for side: float in [-1.0, 1.0]:
			s.pos = Vector3.ZERO
			enemy.pos = Vector3(side, 0, -12)
			pi._assist.reset()
			pi.yaw = 0.0
			pi.pitch = 0.0
			while s.pos.z > -11.9:
				r.app.session.client.previous_pos = s.pos
				pi._process(DT)
				s.pos += Vector3(-sin(pi.yaw), 0, -cos(pi.yaw)) * speed * DT
			r.app.session.client.previous_pos = s.pos
			note("%.1f m/s, nemico a %.0f m di lato: girata %.1f°, deviato di %.2f m" % [speed, side, rad_to_deg(pi.yaw), s.pos.x])
			check(rad_to_deg(absf(pi.yaw)) <= 7.5 and absf(s.pos.x) <= 1.1, "il percorso si piega poco")
	# Il moto del nemico invece si segue come sempre.
	s.pos = Vector3.ZERO
	r.app.session.client.previous_pos = s.pos
	enemy.pos = Vector3(0, 0, -15)
	pi._assist.reset()
	_aim(0.0)
	near(_follow(5.0, 5), 0.85, 0.01, "nemico che si sposta")
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	await r.close()


## Lo stesso nemico torna in vista, da dietro un riparo o dopo la morte: l'aiuto rientra in 0,10 s.
func test_rientro_graduale() -> void:
	await _begin(15.0, [ArenaData.box("riparo", Vector3(-5, 0, -10), Vector3(-1, 5, -9))])
	for how: String in ["riparo", "morte"]:
		for fps: int in [30, 60, 144]:
			enemy.pos = Vector3(0, 0, -15)
			pi._assist.reset()
			_aim(1.0)
			_follow(0.0)
			if how == "riparo":
				enemy.pos.x = -3.0
				_aim(0.0)
			else:
				enemy.dead = true
			for i in 12:
				pi._process(DT)
			check(pi._assist.target == 0, "%s: perso" % how)
			enemy.dead = false
			enemy.pos = Vector3(0, 0, -15)
			pi._process(0.0001) # Il salto di posizione non conta.
			_aim(0.0)
			var speeds := []
			for i in ceili(fps * 0.2):
				enemy.pos.x += 5.0 / fps
				var was := pi.yaw
				pi._process(1.0 / fps)
				speeds.append(rad_to_deg(was - pi.yaw) * fps)
			check(speeds[0] < 16.3 * minf(10.0 / fps, 1.0), "%s, %d fps: primo fotogramma a %.1f°/s" % [how, fps, speeds[0]])
			check(speeds[-1] > 15.0, "%s, %d fps: poi pieno (%.1f°/s)" % [how, fps, speeds[-1]])
	await r.close()


## Conta la levetta, non come ci si muove né cosa si impugna: senza L2 l'aggancio è sempre lo stesso.
func test_aggancio_in_ogni_stato() -> void:
	await _begin()
	var s := r.state()
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0) # Sparando senza mirare.
	for weapon in 3:
		_ads(weapon, 0.0)
		for mode: PlayerState.Mode in PlayerState.Mode.values():
			s.mode = mode
			for sprint: bool in [false, true]:
				s.sprinting = sprint
				enemy.pos = Vector3(0, 0, -15)
				pi._assist.reset()
				_aim(0.0)
				near(_follow(5.0, 5), 0.85, 0.01, "arma %d, stato %s, corsa %s" % [weapon, PlayerState.Mode.find_key(mode), sprint])
	await r.close()


## Con la levetta sinistra in uso la destra porta sempre via la visuale dal nemico.
func test_la_destra_vince_sull_aggancio() -> void:
	await _begin()
	for level: AimAssist.Level in [LIGHT, NORMAL]:
		r.app.settings.aim_assist = level
		for weapon in 3:
			for ads: bool in [false, true]:
				_ads(weapon, float(ads))
				for push: float in [0.3, 0.5, 0.8, 1.0]:
					enemy.pos.x = 0.0
					pi._assist.reset()
					_aim(2.0)
					_follow(0.0)
					_aim(2.0)
					r.axis(JOY_AXIS_RIGHT_X, -(0.15 + 0.85 * push)) # Verso sinistra, lontano dal busto.
					var was := pi.yaw
					pi._process(DT)
					var turned := rad_to_deg(pi.yaw - was)
					var alone := 180.0 * push * push / pi.zoom() * DT * pi._assist.slow
					r.axis(JOY_AXIS_RIGHT_X, 0.0)
					near(turned, alone, 1e-3, "livello %d, arma %d, mira %s, corsa %.1f: nessuna resistenza" % [level, weapon, ads, push])
	await r.close()


## Nemico quasi sopra o sotto: la visuale non gira mai di colpo, né seguendolo né con L2.
func test_quasi_in_verticale() -> void:
	await _begin()
	for case: Array in [[3.0, 0.3], [8.0, 0.3], [8.0, 0.05], [8.0, 3.0], [-8.0, 0.3], [6.0, 4.0]]:
		for pull: bool in [false, true]:
			pi._assist.reset()
			enemy.pos = Vector3(-1.0, case[0], -case[1])
			_ads(0, 0.0)
			_aim(2.0 if pull else 0.0)
			r.axis(JOY_AXIS_TRIGGER_LEFT, 1.0 if pull else 0.0)
			var top := 0.0
			for i in 24:
				enemy.pos.x += 5.0 * DT
				var was := pi.yaw
				pi._process(DT)
				top = maxf(top, absf(rad_to_deg(angle_difference(was, pi.yaw))) / DT)
			r.axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			for i in 40: # Attesa tra due richiami.
				pi._process(DT)
			check(top < 240.0, "%s, L2 %s: %.0f°/s" % [case, pull, top])
			if absf(case[0]) == 8.0 and case[1] < 1.0:
				near(top, 0.0, 1e-3, "%s, L2 %s: in verticale nessuna rotazione" % [case, pull])
	await r.close()


## Levetta sinistra che trema sul bordo della zona morta: l'inseguimento non va a scatti.
func test_levetta_sul_bordo() -> void:
	await _begin()
	for i in 12:
		pi._process(DT)
	var jump := 0.0
	var last := 0.0
	for i in 60:
		r.axis(JOY_AXIS_LEFT_X, 0.17 if i % 2 else 0.14)
		enemy.pos.x += 5.0 * DT
		var was := pi.yaw
		pi._process(DT)
		var speed := absf(rad_to_deg(angle_difference(was, pi.yaw))) / DT
		if i > 1:
			jump = maxf(jump, absf(speed - last))
		last = speed
	check(jump < 4.0, "variazione massima %.1f°/s" % jump)
	r.axis(JOY_AXIS_LEFT_X, 1.0)
	enemy.pos.x = 0.0
	pi._assist.reset()
	_aim(0.0)
	pi._process(DT)
	near(_follow(5.0), 0.85, 0.05, "levetta in uso: inseguimento pieno")
	await r.close()
