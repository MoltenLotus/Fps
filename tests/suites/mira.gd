extends TestSuite
## R30: aiuto alla mira con il pad. Nemico e fotogrammi imposti dalla prova, input simulato.

const DT := 1.0 / 60.0
const EYE := 1.65

var r: AppRig
var pi: PlayerInput
var enemy: Protocol.RemoteView


## Io fermo nell'origine e un nemico davanti, a `distance` metri verso -Z.
func _begin(distance := 20.0, pieces: Array = []) -> void:
	r = AppRig.new(tree)
	r.app.settings.aim_assist = true
	r.app.settings.pad_sens = 2.0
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
	enemy = Protocol.RemoteView.new()
	enemy.id = 5
	enemy.pos = Vector3(0, 0, -distance)
	c._remotes = {5: [[0, enemy]]}
	pi._hands_off = INF
	r.axis(JOY_AXIS_LEFT_X, 1.0) # Una levetta in uso, senza girare.
	_aim(0.0)


## Punta di lato, `degrees` a sinistra del busto.
func _aim(degrees: float) -> void:
	var d := enemy.pos + HitZones.chest(enemy.low(), GameConfig.new()) - Vector3(0, EYE, 0)
	pi.yaw = atan2(-d.x, -d.z) + deg_to_rad(degrees)
	pi.pitch = atan2(d.y, Vector2(d.x, d.z).length())


## Quanto gira la levetta destra in un fotogramma rispetto a quanto girerebbe da sola.
func _slowdown(degrees: float) -> float:
	pi._assist.reset()
	_aim(degrees)
	var from := pi.yaw
	r.axis(JOY_AXIS_RIGHT_X, 1.0)
	pi._process(DT)
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	return -rad_to_deg(angle_difference(from, pi.yaw)) / (90.0 * 2.0 * DT)


## Gradi al secondo di rotazione della visuale mentre il nemico si sposta di lato.
func _follow(speed: float, frames := 30) -> float:
	pi._process(DT)
	var from := pi.yaw
	for i in frames:
		enemy.pos.x += speed * DT
		pi._process(DT)
	return -rad_to_deg(angle_difference(from, pi.yaw)) / (frames * DT)


func test_rallentamento() -> void:
	await _begin()
	for a: float in [0.0, 1.0, 2.9, -2.9]:
		near(_slowdown(a), 0.6, 0.001, "a %.1f°" % a)
	for a: float in [3.2, -3.2, 10.0, 180.0]:
		near(_slowdown(a), 1.0, 0.001, "a %.1f°" % a)
	enemy.pos.z = -39.5
	near(_slowdown(0.0), 0.6, 0.001, "a 39,5 m")
	enemy.pos.z = -40.5
	near(_slowdown(0.0), 1.0, 0.001, "oltre 40 m")
	await r.close()


func test_agganciamento() -> void:
	await _begin()
	near(_follow(5.0, 10), rad_to_deg(5.0 / 20.0) * 0.4, 0.3, "segue il 40% dello spostamento")
	enemy.pos = Vector3(0, 0, -20)
	_aim(0.0)
	near(_follow(-5.0, 10), -rad_to_deg(5.0 / 20.0) * 0.4, 0.3, "anche dall'altra parte")
	enemy.pos = Vector3(0, 0, -5)
	_aim(0.0)
	near(_follow(9.0, 1), 30.0, 0.05, "al massimo 30° al secondo")
	enemy.pos = Vector3(0, 0, -20)
	_aim(2.5)
	near(_follow(-1.0, 5), 0.0, 1e-5, "tra 2° e 3° non segue")
	_aim(1.0)
	near(_follow(0.0), 0.0, 1e-5, "bersaglio fermo: nessuno scatto verso di lui")
	# Ricomparsa e cambio di posa spostano il bersaglio, ma non sono movimento.
	_aim(0.0)
	pi._process(DT)
	var was := Vector2(pi.yaw, pi.pitch)
	enemy.pos.x = 0.3
	enemy.teleports = 1
	pi._process(DT)
	enemy.crouched = true
	pi._process(DT)
	check(Vector2(pi.yaw, pi.pitch) == was, "ricomparsa o accovacciamento del bersaglio: mira ferma")
	await r.close()


func test_levette_ferme() -> void:
	await _begin()
	r.axis(JOY_AXIS_LEFT_X, 0.14)
	_aim(0.5)
	var was := Vector2(pi.yaw, pi.pitch)
	_follow(6.0)
	check(Vector2(pi.yaw, pi.pitch) == was, "a levette ferme, o nella zona morta, la mira non si muove")
	await r.close()


## Pareti, morti, protetti, propria morte e fine partita: nessun effetto.
func test_mai() -> void:
	await _begin(20.0, [ArenaData.box("parete", Vector3(-5, 0, -10), Vector3(-1, 5, -9)), ArenaData.box("riparo", Vector3(20, 0, -10), Vector3(30, 1.35, -9))])
	near(_slowdown(0.0), 0.6, 0.001, "in vista")
	enemy.pos = Vector3(-6, 0, -20)
	near(_slowdown(0.0), 1.0, 0.001, "dietro una parete")
	near(_follow(1.0, 5), 0.0, 1e-5, "dietro una parete non segue")
	enemy.pos = Vector3(0, 0, -20)
	var s := r.state()
	for case: Array in [[enemy, "dead"], [enemy, "protected"], [s, "dead"], [s, "frozen"]]:
		case[0].set(case[1], true)
		near(_slowdown(0.0), 1.0, 0.001, "%s: non rallenta" % case[1])
		_aim(0.0)
		near(_follow(1.0, 5), 0.0, 1e-5, "%s: non segue" % case[1])
		case[0].set(case[1], false)
		enemy.pos = Vector3(0, 0, -20)
	near(_slowdown(0.0), 0.6, 0.001, "di nuovo in vista")
	check(pi.sample().buttons == 0, "non spara mai da solo")
	await r.close()


func test_spento_da_mouse_e_tastiera() -> void:
	await _begin()
	for case: Array in [["mouse", func() -> void: r.mouse(Vector2(1, 0))], ["tasto", func() -> void:
			r.key(KEY_E, true)
			r.key(KEY_E, false)], ["clic", func() -> void: r.click(MOUSE_BUTTON_RIGHT, true)]]:
		r.axis(JOY_AXIS_LEFT_X, 1.0)
		near(_slowdown(0.0), 0.6, 0.001, "%s: prima attivo" % case[0])
		case[1].call()
		near(_slowdown(0.0), 1.0, 0.001, "%s: si spegne subito" % case[0])
		r.click(MOUSE_BUTTON_RIGHT, false)
		r.axis(JOY_AXIS_LEFT_X, 1.0)
		near(_slowdown(0.0), 1.0, 0.001, "%s: usati insieme resta spento" % case[0])
		pi._process(0.6)
	r.key(KEY_W, true)
	pi._process(1.0)
	near(_slowdown(0.0), 1.0, 0.001, "con un tasto della tastiera tenuto resta spento")
	r.key(KEY_W, false)
	await r.close()


## Voce spenta: gli stessi input danno gli stessi comandi che si avrebbero senza nemici.
func test_disattivato() -> void:
	await _begin()
	var runs := []
	for mode: String in ["spento", "senza nemici", "acceso"]:
		r.app.settings.aim_assist = mode != "spento"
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
	r.app.settings.aim_assist = true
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
	near(pi._assist.slow, 0.6, 0.001, "levetta rallentata in partita")
	var c: PlayerCmd = server.players[r.app.session.client.id].last_cmd
	near(angle_difference(c.yaw_rad(), pi.yaw), 0.0, 0.02, "al server arriva solo lo sguardo")
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	await r.close()
