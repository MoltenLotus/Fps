extends TestSuite
## R39-R41 e R44: le due manovre in rete, con client truccati, nel disegno e nei suoni.
## Tra parentesi quadre il criterio di docs/requisiti-parte-3.md che ogni prova copre.

const J := PlayerCmd.JUMP
const S := PlayerCmd.SPRINT
const F := Vector2(0, 1)
const M := PlayerState.Mode
const NONE := PlayerState.Climb.NONE
const VAULT := PlayerState.Climb.VAULT
const UP := PlayerState.Climb.UP
const LONGEST := 30


## Conta le manovre iniziate guardando uno stato a ogni passo.
class Watch:
	var kinds: Array[int] = []
	var places: Array[Vector3] = []
	var longest := 0
	var _was := NONE
	var _run := 0

	func see(s: PlayerState) -> void:
		if s.climb != NONE:
			if _was == NONE:
				kinds.append(s.climb)
				places.append(s.climb_to)
				_run = 0
			_run += 1
			longest = maxi(longest, _run)
		_was = s.climb


# --- Rete ---

## [13] 100 ms ± 10 e perdita del 2% per 5 minuti: ogni manovra avviene una volta sola, nello
## stesso ordine, su client e server; le correzioni restano nei limiti di R15.
func test_manovre_con_perdita() -> void:
	var lan := Lan.new()
	var corr := Stats.new()
	var drivers: Array[ClimbDriver] = []
	var mine: Array[Watch] = []
	var theirs: Array[Watch] = []
	var quiet: Array[int] = []
	for i in 4:
		lan.join(100.0, 10.0, 0.02)
		drivers.append(ClimbDriver.new(60 + i, i * 2))
		mine.append(Watch.new())
		theirs.append(Watch.new())
		quiet.append(0)
	lan.run(60)
	for c in lan.clients:
		c.corrected.connect(corr.add)
	var same := [0]
	var after := func() -> void:
		for k in 4:
			var c := lan.clients[k]
			var p := lan.player(c)
			mine[k].see(c.state)
			theirs[k].see(p.state)
			# A parità di comando elaborato lo stato è lo stesso, anche a metà manovra.
			var then := c.predicted_at(p.last_seq)
			if p.state.climb != NONE and then != null and then.teleports == p.state.teleports:
				same[0] += 1
				check(then.pos.distance_to(p.state.pos) < 0.001 and then.climb == p.state.climb and then.climb_ticks == p.state.climb_ticks, "comando %d: stato diverso a metà manovra" % p.last_seq)
	for i in 18000:
		for k in 4:
			# Tra un tratto e l'altro i comandi tacciono, perché nessuno sia spostato a metà di uno.
			if quiet[k] == 0 and drivers[k].done(lan.clients[k].state):
				quiet[k] = 40
			if quiet[k] == 20:
				drivers[k].leg = (drivers[k].leg + 1) % ClimbDriver.LEGS.size()
				lan.player(lan.clients[k]).state.respawn(drivers[k].start())
			quiet[k] = maxi(quiet[k] - 1, 0)
		lan.run(1, func(k: int, c: GameClient) -> PlayerCmd: return drivers[k].next(c.state) if quiet[k] == 0 else PlayerCmd.new(), after)
	lan.run(60, Callable(), after)
	var total := {VAULT: 0, UP: 0}
	for k in 4:
		check(lan.clients[k].status == GameClient.Status.PLAYING, "ancora collegato")
		check(mine[k].kinds == theirs[k].kinds, "giocatore %d: %d manovre viste dal client, %d dal server" % [k, mine[k].kinds.size(), theirs[k].kinds.size()])
		check(maxi(mine[k].longest, theirs[k].longest) <= LONGEST, "durata massima %d passi" % theirs[k].longest)
		for kind in theirs[k].kinds:
			total[kind] += 1
	check(total[VAULT] >= 100 and total[UP] >= 100, "manovre: %s" % total)
	check(same[0] > 1000, "confronti a metà manovra: %d" % same[0])
	# Gli spostamenti imposti dalla prova non sono correzioni della previsione.
	check(corr.percentile(0.95) <= 0.10 and corr.top() <= 0.50, "correzione al 95%% %.3f m, massima %.3f m" % [corr.percentile(0.95), corr.top()])
	note("5 minuti a 100 ms ± 10 e 2%%: %d scavalcamenti e %d arrampicate, una volta sola su client e server; correzione massima %.3f m" % [total[VAULT], total[UP], corr.top()])
	lan.close()


## [13] A 200 ms e 5% la partita resta collegata; due giocatori sullo stesso bordo salgono entrambi.
func test_rete_peggiore_e_stesso_bordo() -> void:
	var lan := Lan.new()
	for i in 2:
		lan.join(200.0, 20.0, 0.05)
	lan.run(120)
	var climbs := [0, 0]
	for round_ in 20:
		for c in lan.clients:
			lan.player(c).state.respawn(Vector3(6.2, 0.01, 4.5))
		lan.run(60)
		var up := [false, false]
		for i in 60:
			lan.run(1, func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F if i < 40 else Vector2.ZERO, -PI * 0.5, 0.0, J if i < 10 else 0))
			for k in 2:
				up[k] = up[k] or lan.player(lan.clients[k]).state.climb == UP
		for k in 2:
			climbs[k] += int(up[k])
			near(lan.player(lan.clients[k]).state.pos.y, 1.5, 0.02, "giro %d, giocatore %d: sopra la cassa" % [round_, k])
	check(climbs == [20, 20], "salgono entrambi: %s" % [climbs])
	for c in lan.clients:
		check(c.status == GameClient.Status.PLAYING, "200 ms e 5%: ancora collegato")
	lan.close()


## Client che manda ciò che vuole, quando vuole.
class Cheat:
	var lan := Lan.new()
	var end: MemoryLink.ClientEnd
	var player: GameServer.Player
	var seq := 0

	func _init() -> void:
		end = lan.link.connect_client()
		end.send(0, Protocol.hello(), true)
		lan.run(3)
		player = lan.server.players.values()[-1]

	func send(move: Vector2, yaw: float, buttons: int) -> void:
		seq += 1
		var c := PlayerCmd.make(move, yaw, 0.0, buttons)
		c.seq = seq
		end.send(0, Protocol.commands([c] as Array[PlayerCmd]), false)


## [14] Salto sempre premuto, sguardo casuale, comandi in eccesso o a singhiozzo: nessuna quota,
## velocità o durata impossibile a un giocatore normale.
func test_client_truccati() -> void:
	var total := 0
	for style: String in ["salto tenuto", "salto a raffica", "eccesso", "singhiozzo"]:
		var x := Cheat.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(style)
		var w := Watch.new()
		var s := x.player.state
		var started := 0.0
		var yaw := 0.0
		var leg: Array = ClimbDriver.LEGS[0]
		for i in 9000:
			if i % 150 == 0:
				leg = ClimbDriver.LEGS[i / 150 % ClimbDriver.LEGS.size()]
				s.respawn(leg[0] + Vector3(0, 0.01, 0))
			if i % 20 == 0:
				var to: Vector3 = leg[1] - s.pos
				yaw = atan2(-to.x, -to.z) + rng.randfn() * 0.4 if rng.randf() < 0.8 else rng.randf() * TAU
			var n: int = {"eccesso": 1 + int(i % 3 == 0), "singhiozzo": 1 if i % 24 < 9 else 0}.get(style, 1)
			for k in n:
				var held := style == "salto tenuto" or rng.randf() < 0.5
				x.send(F, yaw + (rng.randf_range(-3, 3) if style == "eccesso" and s.climb != NONE else 0.0), S | (J if held else 0))
			var was := s.climb
			var from := s.pos
			var teleports := s.teleports
			var steps := x.player.steps_done
			x.lan.run(1)
			w.see(s)
			var done := maxi(x.player.steps_done - steps, 1)
			if was == NONE and s.climb != NONE:
				started = from.y
				check(s.climb_to.y - from.y <= 1.9 + 0.03, "%s: bordo a %.2f m" % [style, s.climb_to.y - from.y])
			if s.teleports == teleports and (was != NONE or s.climb != NONE):
				check(from.distance_to(s.pos) <= 0.2 * done, "%s: spostamento di %.2f m in %d passi" % [style, from.distance_to(s.pos), done])
				check(s.pos.y - started <= 1.9 + 0.03, "%s: salito di %.2f m" % [style, s.pos.y - started])
			check(s.horizontal_speed() <= x.lan.server.cfg.max_horizontal_speed + 0.01, "%s: velocità %.1f" % [style, s.horizontal_speed()])
		check(x.lan.server.players.has(x.player.id), style + ": ancora in partita")
		check(w.longest <= LONGEST, "%s: durata massima %d passi" % [style, w.longest])
		# Chi non rilascia mai il salto, nemmeno ricomparendo, vale una pressione sola.
		check(w.kinds.size() <= 1 if style == "salto tenuto" else w.kinds.size() >= 10, "%s: manovre %d" % [style, w.kinds.size()])
		total += w.kinds.size()
		x.lan.close()
	note("quattro client truccati: %d manovre, tutte nei limiti" % total)


## [14] Dichiarare posizione, bordo o manovra: il comando ha solo i suoi 10 byte, il resto si rifiuta.
func test_dichiarazioni_ignorate() -> void:
	check(PlayerCmd.BYTES == 10, "comando di %d byte" % PlayerCmd.BYTES)
	var x := Cheat.new()
	for i in 30:
		x.send(Vector2.ZERO, 0.0, 0)
		x.lan.run(1)
	var at := x.player.state.pos
	var lie := x.player.state.copy()
	lie.climb = UP
	lie.climb_lock = true
	lie.climb_to = Vector3(0, 9, 0)
	lie.climb_dir = Vector2(0, -1)
	lie.climb_arc = Vector2(0.2, 0.4)
	lie.climb_ticks = 5
	var state := PackedByteArray()
	state.resize(PlayerState.BYTES)
	lie.write(state, 0)
	var cmd := PlayerCmd.make(Vector2.ZERO, 0.0, 0.0, 0)
	cmd.seq = x.seq + 1
	for data: PackedByteArray in [Protocol.commands([cmd] as Array[PlayerCmd]) + state, state]:
		x.end.send(0, data, false)
		x.lan.run(2)
	check(x.player.state.pos.distance_to(at) < 0.01 and x.player.state.climb == NONE, "stato dichiarato ignorato (%s)" % x.player.state.pos)
	x.lan.close()


## [14] Comandi assenti oltre 250 ms: la manovra finisce con la sua durata, poi i comandi sono rilasciati.
func test_comandi_assenti() -> void:
	var x := Cheat.new()
	x.player.state.respawn(Vector3(6.3, 0.01, 4.5))
	for i in 20:
		x.send(Vector2.ZERO, -PI * 0.5, 0)
		x.lan.run(1)
	while x.player.state.climb == NONE and x.seq < 60:
		x.send(F, -PI * 0.5, J)
		x.lan.run(1)
	check(x.player.state.climb == UP, "manovra iniziata")
	var steps := x.player.steps_done
	var t := 0
	while x.player.state.climb != NONE and t < 120:
		x.lan.run(1)
		t += 1
	check(x.player.steps_done - steps <= LONGEST and t <= LONGEST + 16, "finisce lo stesso, in %d passi" % t)
	x.lan.run(60)
	near(x.player.state.pos.y, 1.5, 0.02, "in piedi sulla cassa")
	check(x.player.state.vel == Vector3.ZERO, "e fermo: comandi rilasciati")
	x.lan.close()


## [12] La vista degli altri distingue le due manovre negli stessi 19 byte; l'aggiornamento con otto
## partecipanti in manovra resta sotto 400 byte e il traffico sotto 256 kbit/s.
func test_vista_remota_e_traffico() -> void:
	check(Protocol.REMOTE_BYTES == 19, "vista di %d byte" % Protocol.REMOTE_BYTES)
	var size := Protocol.SNAPSHOT_HEAD + 7 * Protocol.REMOTE_BYTES + 8 * Protocol.SCORE_BYTES
	check(size < 400, "aggiornamento di %d byte" % size)
	var lan := Lan.new()
	var drivers: Array[ClimbDriver] = []
	for i in 8:
		lan.join(60.0, 5.0, 0.01)
		drivers.append(ClimbDriver.new(80 + i, i))
	lan.run(60)
	for e: MemoryLink.ClientEnd in lan.ends:
		e.bytes_up = 0
		e.bytes_down = 0
		e.packets_down = 0
	var seen := {NONE: 0, VAULT: 0, UP: 0}
	var wrong := [0]
	var viewer := lan.clients[0]
	var truth := {}
	for i in 1200:
		for k in 8:
			if drivers[k].done(lan.clients[k].state):
				lan.player(lan.clients[k]).state.respawn(drivers[k].start())
		lan.run(1, func(k: int, c: GameClient) -> PlayerCmd: return drivers[k].next(c.state))
		for k in range(1, 8):
			var id := lan.clients[k].id
			truth[Vector2i(id, lan.server.tick_count)] = lan.server.players[id].state.climb
			var v := viewer.remote_view(id, viewer.render_tick())
			seen[v.climb] += 1
			var t := floori(viewer.render_tick())
			# Tra due aggiornamenti la vista può anticipare o ritardare di due passi.
			var options := range(t - 2, t + 4).map(func(n: int) -> int: return truth.get(Vector2i(id, n), v.climb))
			wrong[0] += int(v.climb not in options)
	check(seen[VAULT] > 100 and seen[UP] > 100, "manovre viste: %s" % seen)
	check(wrong[0] == 0, "%d viste con la manovra sbagliata" % wrong[0])
	for e: MemoryLink.ClientEnd in lan.ends:
		var down := (e.bytes_down + e.packets_down * 44) * 8 / 20000.0
		check(down < 256 and (e.bytes_up + 1200 * 44) * 8 / 20000.0 < 256, "traffico in entrata %.0f kbit/s" % down)
	note("aggiornamento con otto partecipanti: %d byte" % size)
	lan.close()


# --- Disegno ---

## Partita ferma: simulazione e fotogrammi avanzati a mano, su un ostacolo vero dell'arena.
func _still(at: Vector3, bots := 0) -> AppRig:
	var r := AppRig.new(tree)
	await r.solo(bots)
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	_put(r, at)
	return r


func _put(r: AppRig, at: Vector3, yaw := -PI * 0.5) -> void:
	r.app.player_input.yaw = yaw
	r.app.player_input.pitch = -0.2
	r.state().respawn(at)
	for i in 60:
		_step(r, Vector2.ZERO, 0)
		_frame(r, 1.0 / 60.0, 1.0)


func _step(r: AppRig, move: Vector2, buttons: int) -> void:
	var c := r.app.session.client
	c._clock += 1
	c.previous_pos = c.state.pos
	c.sim.step(c.state, PlayerCmd.make(move, r.app.player_input.yaw, r.app.player_input.pitch, buttons))


func _frame(r: AppRig, delta: float, fraction: float) -> void:
	var v := r.app.view
	v.weapon.advance_aim(r.app.session.client, fraction)
	v._update_camera(delta, fraction)
	v.weapon.update(delta, r.app.session.client, Vector2(r.app.player_input.yaw, r.app.player_input.pitch), v.camera, true)
	v._own_sounds(delta)


const STARTS := {"cassa": Vector3(6.2, 0.01, 4.5), "muretto": Vector3(-9.95, 0.01, 5.0)}


## [16] A 30, 60 e 144 fotogrammi al secondo: visuale continua, al massimo 0,20 m per passo, senza
## inclinazioni o zoom; il disegno non cambia la simulazione.
func test_visuale_durante_la_manovra() -> void:
	var r := await _still(STARTS.cassa)
	var v := r.app.view
	for name: String in STARTS:
		for low: bool in [false, true]: # Partendo in piedi o abbassati.
			var plain := SimRig.arena(STARTS[name])
			for fps: int in [30, 60, 144]:
				_put(r, STARTS[name])
				var what := "%s, %s, %d fotogrammi" % [name, "abbassati" if low else "in piedi", fps]
				for i in 30:
					_step(r, Vector2.ZERO, PlayerCmd.CROUCH if low else 0)
					_frame(r, 1.0 / 60.0, 1.0)
				plain.s = r.state().copy()
				var fov := v.camera.fov
				var spent := 0.0
				var shown := 0.0
				var last := v.camera.position
				var last_at := 0.0
				var worst := 0.0
				var climbed := 0
				var i := 0
				while i < 90:
					var time := shown + 1.0 / fps
					while spent <= time:
						var cmd := J if i >= 3 and i < 12 else 0
						_step(r, F if i < 50 else Vector2.ZERO, cmd | (PlayerCmd.CROUCH if low and i < 3 else 0))
						plain.sim.step(plain.s, PlayerCmd.make(F if i < 50 else Vector2.ZERO, r.app.player_input.yaw, r.app.player_input.pitch, cmd | (PlayerCmd.CROUCH if low and i < 3 else 0)))
						climbed += int(r.state().climb != NONE)
						spent += 1.0 / 60.0
						i += 1
					shown = time
					_frame(r, 1.0 / fps, clampf(1.0 - (spent - time) * 60.0, 0.0, 1.0))
					# Il limite è per passo di simulazione: a 30 fotogrammi ne passano due.
					if climbed > 0 and i < 50:
						worst = maxf(worst, v.camera.position.distance_to(last) / maxf(60.0 / fps, 1.0))
						check(absf(v.camera.rotation.z) < 0.0001 and absf(v.camera.fov - fov) < 0.001, what + ": nessuna inclinazione né zoom")
						check(absf(angle_difference(v.camera.rotation.y, r.app.player_input.yaw)) < 0.0001, what + ": lo sguardo resta del giocatore")
					last = v.camera.position
				check(climbed > 15, what + ": manovra eseguita")
				check(worst <= 0.20, "%s: spostamento massimo %.3f m per passo" % [what, worst])
				check(r.state().pos == plain.s.pos and r.state().nearly_equals(plain.s), what + ": il disegno non cambia la simulazione")
	await r.close()


## [16] L'arma si abbassa entro 0,10 s e torna in posizione entro 0,15 s dalla fine; il cannocchiale
## si chiude; un colpo prenotato non aspetta l'animazione.
func test_arma_durante_la_manovra() -> void:
	var r := await _still(STARTS.cassa)
	var gun: Node3D = r.app.view.weapon._gun
	for w in 3:
		r.state().weapon = w
		_put(r, STARTS.cassa)
		r.state().weapon = w
		var rest := gun.position
		var since := 0
		var fired := -1
		var ended := -1
		for i in 90:
			_step(r, F if i < 30 else Vector2.ZERO, J if i == 2 else (PlayerCmd.FIRE if i == 15 else 0))
			_frame(r, 1.0 / 60.0, 1.0)
			since = since + 1 if r.state().climb != NONE else 0
			if since == 6:
				check(gun.position.y < rest.y - 0.05, "arma %d: abbassata dopo 0,10 s (%.3f)" % [w, gun.position.y - rest.y])
				check(r.app.view.weapon._climb == 1.0, "arma %d: mano sul bordo" % w)
			if since == 0 and i > 20 and ended < 0:
				ended = i
			if r.app.session.client.sim.shot != null:
				fired = i
			if ended > 0 and i == ended + 9:
				check(r.app.view.weapon._climb == 0.0, "arma %d: di nuovo in posizione dopo 0,15 s" % w)
		check(fired == ended + 1, "arma %d: colpo prenotato al primo passo utile (%d, fine %d)" % [w, fired, ended])
	await r.close()


## [16] In ogni istante delle due manovre, vere e viste come le riceve un altro giocatore, la testa
## disegnata resta entro 0,10 m dalla zona colpibile.
func test_testa_delle_sagome() -> void:
	var worst := {}
	for e: Array in [[0.9, 0.4, 9.0], [1.1, 0.4, 9.0], [1.5, 3.0, 9.0], [1.9, 3.0, 9.0], [0.6, 3.0, 9.0], [1.5, 3.0, 1.2]]:
		for speed: float in [0.0, 7.0]:
			for turn: float in [0.0, 1.5, 3.1]:
				for pitch: float in [-1.4, 0.0, 1.4]:
					var rig := SimRig.new([ArenaData.box("crate", Vector3(-9, 0, -0.5 - e[1]), Vector3(9, e[0], -0.5)), ArenaData.box("roof", Vector3(-9, e[0] + e[2], -9), Vector3(9, e[0] + e[2] + 1, -0.5))])
					var a := RemoteAvatar.new(3)
					tree.root.add_child(a)
					rig.s.vel = Vector3(0, 0, -speed)
					rig.step(F, J)
					check(rig.s.climb != NONE, "manovra partita (%s)" % [e])
					a.ledge = ClimbSim.ledge(rig.s)
					var stood := 0
					for i in 40:
						var v := Protocol.RemoteView.new()
						for key: String in ["pos", "vel", "mode", "climb", "crouched"]:
							v.set(key, rig.s.get(key))
						v.yaw = turn
						v.pitch = pitch
						v.weapon = int(speed) % 3
						if i == 0: # Già in posa prima dello stacco.
							var before := Protocol.RemoteView.new()
							before.pos = v.pos
							before.yaw = turn
							before.mode = M.GROUND
							for n in 40:
								a.apply(before, 1.0 / 60.0)
						a.apply(v, 1.0 / 60.0)
						var d := a.head_center().distance_to(v.pos + HitZones.head(v.low(), a.cfg))
						stood = stood + 1 if i > 0 and rig.s.climb != NONE else 0
						# Chi si abbassa di colpo per passare sotto un soffitto ha 0,1 s per arrivarci, come in R21.
						if e[2] > 2.0 or i > 6:
							worst[rig.s.climb] = maxf(worst.get(rig.s.climb, 0.0), d)
						rig.step(Vector2.ZERO)
					a.queue_free()
	for key: int in worst:
		check(worst[key] <= 0.10, "manovra %d: testa a %.3f m dalla zona" % [key, worst[key]])
	check(worst.has(VAULT) and worst.has(UP), "entrambe le pose")
	note("distanza massima della testa: %.3f m scavalcando, %.3f m arrampicandosi" % [worst.get(VAULT, 0.0), worst.get(UP, 0.0)])


## Le due pose si riconoscono: mani al bordo per arrampicarsi, gambe raccolte per scavalcare.
func test_pose_riconoscibili() -> void:
	var a := RemoteAvatar.new(3)
	tree.root.add_child(a)
	var feet := {}
	var hands := {}
	for climb: int in [NONE, VAULT, UP]:
		var v := Protocol.RemoteView.new()
		v.mode = M.AIR
		v.climb = climb as PlayerState.Climb
		v.vel = Vector3(0, 2, -3)
		a.ledge = Vector3(0, 1.2, -0.45)
		for i in 60:
			a.apply(v, 1.0 / 60.0)
		feet[climb] = minf(a._bones[BodyModel.FOOT_L].origin.y, a._bones[BodyModel.FOOT_R].origin.y)
		hands[climb] = maxf(a._bones[BodyModel.HAND_L].origin.distance_to(Vector3(0, 1.2, -0.45)), a._bones[BodyModel.HAND_R].origin.distance_to(Vector3(0, 1.2, -0.45)))
	check(feet[VAULT] > feet[UP] + 0.1, "gambe raccolte: piedi a %.2f m contro %.2f" % [feet[VAULT], feet[UP]])
	check(hands[UP] < 0.35, "entrambe le mani al bordo (%.2f m)" % hands[UP])
	check(hands[NONE] > hands[UP] and hands[VAULT] > hands[UP], "solo arrampicandosi")
	a.queue_free()


# --- Suoni ---

## [17] Uno per manovra, al posto del salto, anche dopo una correzione di rete.
func test_suono_proprio() -> void:
	var r := await _still(STARTS.cassa)
	while not SoundSynth.ready():
		await tree.process_frame
	for key: String in ["scavalca", "arrampica"]:
		check(SoundSynth.sound(key).get_length() <= 0.30, "%s: %.2f s" % [key, SoundSynth.sound(key).get_length()])
	var played := r.app.view.audio.played
	for name: String in STARTS:
		var key: String = {"cassa": "arrampica", "muretto": "scavalca"}[name]
		for shake: bool in [false, true]:
			for round_ in 3:
				_put(r, STARTS[name])
				var before := [played.get(key, 0), played.get("salto", 0)]
				var s := r.state()
				for i in 50:
					_step(r, F if i < 30 else Vector2.ZERO, J if i in [2, 3] else 0)
					if shake and i in [12, 18]:
						# Una correzione: per un fotogramma la manovra sparisce, poi torna un poco spostata.
						var climb := s.climb
						s.climb = NONE
						_frame(r, 1.0 / 60.0, 1.0)
						s.climb = climb
						r.app.view._climb_to += Vector3(0.05, 0, 0.05)
					_frame(r, 1.0 / 60.0, 1.0)
				check(played.get(key, 0) == before[0] + 1, "%s: %d suoni per una manovra" % [name, played.get(key, 0) - before[0]])
				check(played.get("salto", 0) == before[1], name + ": non si aggiunge al suono del salto")
	await r.close()


## [17] Quello degli altri parte dalla loro posizione, una volta sola.
func test_suono_altrui() -> void:
	var r := await _still(STARTS.cassa)
	while not SoundSynth.ready():
		await tree.process_frame
	var view := r.app.view
	for name: String in STARTS:
		var key: String = {"cassa": "arrampica", "muretto": "scavalca"}[name]
		var rig := SimRig.arena(STARTS[name])
		rig.face(Vector3.RIGHT)
		view.camera.position = STARTS[name] + Vector3(2, 2, 6)
		var before := [view.audio.played.get(key, 0), view.audio.played.get("salto", 0)]
		var voice: GameAudio.Voice = null
		for i in 50:
			rig.step(F if i < 30 else Vector2.ZERO, J if i in [5, 6] else 0)
			var v := Protocol.RemoteView.new()
			for prop: String in ["pos", "vel", "mode", "climb", "crouched"]:
				v.set(prop, rig.s.get(prop))
			view._remote_sounds(9, v)
			view._was[9] = v
			for o: GameAudio.Voice in view.audio.others:
				if o.key == key and o.owner == 9 and voice == null:
					voice = o
					check(o.player.global_position.distance_to(v.pos) < 2.0, name + ": dalla sua posizione")
		check(voice != null and view.audio.played.get(key, 0) == before[0] + 1, "%s: %d suoni per una manovra" % [name, view.audio.played.get(key, 0) - before[0]])
		check(view.audio.played.get("salto", 0) == before[1], name + ": nessun suono di salto")
	await r.close()


## A 20 fotogrammi al secondo, nell'applicazione vera: stessa durata e stesso arrivo.
func test_venti_fotogrammi() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var results := []
	for fps: int in [0, 20]:
		Engine.max_fps = fps
		r.app.session.server.players[r.app.session.client.id].state.respawn(STARTS.cassa)
		await r.frames(30)
		r.app.player_input.yaw = -PI * 0.5
		r.key(KEY_W, true)
		r.key(KEY_SPACE, true)
		var ticks := 0
		for i in 80:
			await tree.physics_frame
			ticks += int(r.state().climb != NONE)
			if ticks == 5:
				r.key(KEY_W, false)
				r.key(KEY_SPACE, false)
		results.append([ticks, r.state().pos])
	Engine.max_fps = 0
	check(results[0][0] > 15 and absi(results[0][0] - results[1][0]) <= 1, "durate %d e %d passi" % [results[0][0], results[1][0]])
	check(results[0][1].distance_to(results[1][1]) < 0.02, "arrivi %s e %s" % [results[0][1], results[1][1]])
	await r.close()
