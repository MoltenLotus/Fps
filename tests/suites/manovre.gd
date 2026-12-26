extends TestSuite
## R35-R39 e R44: scavalcare e arrampicarsi in mondi minimi, un passo alla volta.
## Tra parentesi quadre il criterio di docs/requisiti-parte-3.md che ogni prova copre.

const J := PlayerCmd.JUMP
const C := PlayerCmd.CROUCH
const S := PlayerCmd.SPRINT
const FIRE := PlayerCmd.FIRE
const AIM := PlayerCmd.AIM
const F := Vector2(0, 1)
const M := PlayerState.Mode
const NONE := PlayerState.Climb.NONE
const VAULT := PlayerState.Climb.VAULT
const UP := PlayerState.Climb.UP
const RADIUS := 0.4
const LONGEST := 30 ## Passi della manovra più lunga.


## Ciò che è successo in una manovra.
class Done:
	var kind := NONE
	var ticks := 0
	var state: PlayerState ## Al primo passo dopo la fine.


## Ostacolo largo davanti a chi guarda verso -Z, a `gap` metri dal corpo.
func _block(height: float, depth: float, gap := 0.1, base := 0.0) -> Dictionary:
	return ArenaData.box("crate", Vector3(-20, base, -RADIUS - gap - depth), Vector3(20, base + height, -RADIUS - gap))


## Avanza finché parte una manovra o passano `limit` passi, poi fino alla sua fine.
func _follow(r: SimRig, limit: int, move := F, buttons := 0) -> Done:
	var d := Done.new()
	for i in limit:
		if r.s.climb != NONE:
			break
		r.step(move, buttons)
	d.kind = r.s.climb
	while r.s.climb != NONE and d.ticks < 100:
		check(not r.inside_geometry(), "dentro la geometria in %s" % r.s.pos)
		check(r.s.mode == M.AIR and not r.s.jet_on, "in volo e senza jetpack")
		r.step(move, buttons)
		d.ticks += 1
	d.state = r.s.copy()
	return d


## Pressione da terra con una certa velocità, in un mondo dato.
func _press(pieces: Array, speed := 0.0, angle := 0.0, buttons := 0, move := F, at := Vector3(0, 0.01, 0)) -> SimRig:
	var r := SimRig.new(pieces, at)
	r.yaw = deg_to_rad(angle)
	r.s.vel = Vector3(-sin(r.yaw), 0, -cos(r.yaw)) * speed
	r.step(move, buttons | J)
	return r


## In volo, con il bordo `grab` metri sopra i piedi e il salto già tenuto.
func _fly(grab: float, vy: float, jet := false, fuel := 1.0, gap := 0.1) -> SimRig:
	var r := SimRig.new([_block(5.0, 3.0, gap)], Vector3(0, 5.0 - grab, 0))
	r.place(Vector3(0, 0.01, 0))
	r.s.pos = Vector3(0, 5.0 - grab, 0)
	r.s.mode = M.AIR
	r.s.coyote = 0
	r.s.vel = Vector3(0, vy, -3.0)
	r.s.fuel = fuel
	r.s.jet_on = jet
	r.s.prev_buttons = J
	return r


# --- Da terra ---

## [1] Ogni altezza, ogni soglia, con un ostacolo sottile e uno largo.
func test_altezze_e_soglie() -> void:
	var heights := [0.36, 1.09, 1.11, 1.89, 1.91]
	for i in 35:
		heights.append(0.30 + i * 0.05)
	for h: float in heights:
		for depth: float in [0.4, 3.0]:
			var what := "alto %.2f, spesso %.1f" % [h, depth]
			var r := _press([_block(h, depth)])
			if h < 0.355:
				check(r.s.climb == NONE and r.s.vel.y > 6.0, what + ": un gradino, salto normale")
				var walk := SimRig.new([_block(h, depth)])
				walk.run(20, F)
				near(walk.max_y, h, 0.02, what + ": a piedi si sale il gradino")
			elif h > 1.905:
				check(r.s.climb == NONE and r.s.vel.y > 6.0, what + ": salto normale")
			else:
				var want := VAULT if h < 1.105 and depth < 1.0 else UP
				check(r.s.climb == want, "%s: manovra %d invece di %d" % [what, r.s.climb, want])
				near(_follow(r, 0).state.pos.y, h, 0.02, what + ": quota d'arrivo")
	for h: float in [0.9, 1.1]:
		for depth: float in [0.2, 0.4, 0.6, 0.7]:
			check(_press([_block(h, depth)]).s.climb == (VAULT if depth < 0.65 else UP), "alto %.1f, spesso %.1f" % [h, depth])


## [2] Durata, arrivo e velocità d'uscita, per velocità d'ingresso e angolo.
func test_durata_arrivo_uscita() -> void:
	for speed: float in [0.0, 2.5, 5.0, 7.5]:
		for angle: float in [0.0, 30.0, 44.0]:
			var dir := Vector3(-sin(deg_to_rad(angle)), 0, -cos(deg_to_rad(angle)))
			for height: float in [0.5, 0.9, 1.1]:
				var what := "scavalcare %.1f m a %.1f m/s, %.0f°" % [height, speed, angle]
				var r := _press([_block(height, 0.4)], speed, angle, S)
				var d := _follow(r, 0, F, S)
				check(d.kind == VAULT, what)
				near(d.ticks, 60.0 * lerpf(0.40, 0.35, speed / 7.5), 1.01, what + ": durata")
				check(d.state.pos.z < -(0.1 + 0.4 + 2 * RADIUS) + 0.001, what + ": oltre l'ostacolo")
				near(d.state.pos.y, height, 0.02, what + ": quota")
				check(d.state.mode == M.AIR, what + ": esce in volo")
				near(d.state.vel.length(), clampf(speed * 0.9, 3.0, 7.5), 0.05, what + ": velocità")
				check(d.state.vel.normalized().dot(dir) > 0.999, what + ": direzione della spinta")
			for height: float in [0.5, 0.75, 1.2, 1.9]:
				for push: bool in [true, false]:
					var what := "arrampicarsi a %.2f m a %.1f m/s, %.0f°" % [height, speed, angle]
					var r := _press([_block(height, 3.0)], speed, angle)
					var d := _follow(r, 0, F if push else Vector2.ZERO)
					check(d.kind == UP, what)
					near(d.ticks, 60.0 * lerpf(0.30, 0.50, clampf((height - 0.75) / 1.15, 0.0, 1.0)), 1.01, what + ": durata")
					near(d.state.pos.y, height, 0.02, what + ": quota")
					check(d.state.mode == M.GROUND and -d.state.pos.z - RADIUS - 0.1 >= 0.15, what + ": in piedi sopra, oltre il bordo di %.2f m" % (-d.state.pos.z - RADIUS - 0.1))
					near(d.state.vel.length(), 3.0 if push else 0.0, 0.05, what + ": velocità")
		for height: float in [0.9, 1.5]:
			check(_press([_block(height, 0.4)], speed, 50.0).s.climb == NONE, "a 50° nessuna manovra")


## Distanza massima da terra: 0,30 m da fermi, 0,90 m a 7,5 m/s.
func test_distanza() -> void:
	for e: Array in [[0.0, 0.30], [3.75, 0.60], [7.5, 0.90]]:
		check(_press([_block(1.5, 3.0, e[1] - 0.01)], e[0], 0.0, S).s.climb == UP, "a %.1f m/s da %.2f m" % [e[0], e[1] - 0.01])
		check(_press([_block(1.5, 3.0, e[1] + 0.02)], e[0], 0.0, S).s.climb == NONE, "a %.1f m/s non da %.2f m" % [e[0], e[1] + 0.02])
	# Chi è già contro l'ostacolo conta per la velocità che aveva.
	var r := SimRig.new([_block(0.9, 0.4, 3.0)])
	r.until(func() -> bool: return r.s.impact_ticks > 0, 200, F, S)
	r.step(F, S | J)
	near(_follow(r, 0, F, S).state.vel.length(), 6.75, 0.1, "premendo appena dopo l'urto")
	r = SimRig.new([_block(0.9, 0.4, 3.0)])
	r.run(200, F, S)
	r.step(F, S | J)
	near(_follow(r, 0, F, S).state.vel.length(), 3.0, 0.05, "da fermi contro l'ostacolo")


## [3] In sprint su un muretto: si conserva la velocità, lo sprint riprende e si può scivolare.
func test_muretto_in_sprint() -> void:
	for slide: bool in [false, true]:
		var r := SimRig.new([_block(0.9, 0.4, 6.0)])
		r.until(func() -> bool: return r.s.pos.z < -5.6, 200, F, S)
		r.step(F, S | J)
		var d := _follow(r, 0, F, S)
		check(d.kind == VAULT and d.state.vel.length() >= 6.7, "esce a %.2f m/s" % d.state.vel.length())
		if slide:
			r.step(F, S | C)
		check(r.until(func() -> bool: return r.s.mode != M.AIR, 60, F, S), "atterra")
		r.step(F, S)
		check(r.s.mode == M.SLIDE if slide else r.s.sprinting, "al primo passo a terra %s" % ("scivola" if slide else "corre in sprint"))
	var walls := []
	for i in 10:
		walls.append(ArenaData.box("low_wall", Vector3(-3, 0, -6.4 - i * 4.0), Vector3(3, 0.9, -6.0 - i * 4.0)))
	var r := SimRig.new(walls)
	r.until(func() -> bool: return r.s.sprinting and r.s.vel.length() > 7.4, 100, F, S)
	var from := r.s.pos.z
	var t := 0
	var vaults := 0
	while r.s.pos.z > -46.0 and t < 1200:
		var ahead := fposmod(r.s.pos.z + 6.0, 4.0) - RADIUS
		var was := r.s.climb
		r.step(F, S | (J if r.grounded() and ahead < 0.8 and ahead > 0.0 else 0))
		vaults += int(was == NONE and r.s.climb == VAULT)
		t += 1
	check(vaults == 10, "dieci muretti: %d manovre" % vaults)
	var pace := (from - r.s.pos.z) * 60.0 / t
	between(pace, 5.5, 7.5 * 1.05, "dieci muretti: velocità media")
	note("dieci muretti di fila: media %.2f m/s, sprint 7,5" % pace)


## [5] Cassa da 1,5 m: una pressione da qualunque distanza, tenendo il salto.
func test_cassa_da_ogni_distanza() -> void:
	for buttons: int in [0, S]:
		for k in 31:
			var r := SimRig.new([_block(1.5, 3.0, 4.0)])
			r.until(func() -> bool: return r.s.pos.z <= -4.0 + k * 0.05 + 0.001, 200, F, buttons)
			var d := _follow(r, 120, F, buttons | J)
			r.run(20, F, buttons | J)
			check(d.kind == UP and r.s.climb == NONE, "da %.2f m" % (k * 0.05))
			near(r.s.pos.y, 1.5, 0.02, "da %.2f m: quota" % (k * 0.05))


# --- In volo ---

## [4] Quote e velocità della presa in volo.
func test_presa_in_volo() -> void:
	for e: Array in [[0.05, -1.0, true], [0.40, -1.0, true], [0.75, -0.1, true], [0.80, -0.1, false], [0.40, 1.0, true], [0.70, 2.0, true],
			[0.40, -5.9, true], [0.40, -6.1, false]]:
		var r := _fly(e[0], e[1])
		r.step(F, J)
		check((r.s.climb == UP) == e[2], "bordo a %.2f m, velocità verticale %.1f" % [e[0], e[1]])
		if e[2]:
			near(_follow(r, 0, F, J).state.pos.y, 5.0, 0.02, "bordo a %.2f m: si arriva sopra" % e[0])
	for e: Array in [[1.9, true], [4.0, false]]:
		var r := _fly(0.4, e[0], true)
		r.step(F, J)
		check((r.s.climb == UP) == e[1], "con il jetpack a %.1f m/s" % e[0])
		near(r.s.fuel, 1.0, 0.0 if e[1] else 0.1, "carburante")
	# Chi sale con il jetpack a 4 m/s passa sopra da solo.
	var over := _fly(0.4, 4.0, true)
	var climbed := false
	for i in 25:
		over.step(F, J)
		climbed = climbed or over.s.climb != NONE
	check(not climbed and over.s.pos.y > 5.0, "passa sopra senza manovra")
	# Carburante a zero: ci si aggrappa anche con una pressione nuova, che non salta e non accende.
	for fuel: float in [0.0, 1.0]:
		var r := _fly(0.6, -2.0, false, fuel)
		r.s.prev_buttons = 0
		r.step(F, J)
		check(r.s.climb == UP and not r.s.jet_on, "pressione in volo con carburante %.0f" % fuel)
		check(_follow(r, 0, F, J).state.fuel == fuel, "la manovra non tocca il carburante")
	for gap: float in [0.24, 0.27]:
		var r := _fly(0.6, -0.5, false, 1.0, gap)
		r.step(F, J)
		check((r.s.climb == UP) == (gap < 0.25), "in volo, a %.2f m dalla parete" % gap)


## Un salto che passa pulito non si interrompe; uno che urterebbe diventa una presa.
func test_salto_pulito_non_interrotto() -> void:
	for h: float in [0.5, 0.8, 1.0]:
		var free := SimRig.new([_block(h, 3.0, 1.6)])
		free.s.vel = Vector3(0, 0, -7.5)
		var grabbed := false
		free.step(F, S | J)
		for i in 60:
			free.step(F, S | J)
			grabbed = grabbed or free.s.climb != NONE
			if free.grounded():
				break
		check(not grabbed or h > 0.9, "alto %.1f: il salto in sprint da 1,6 m passa da solo" % h)
		near(free.s.pos.y, h, 0.02, "alto %.1f: comunque sopra" % h)


# --- Casi limite, punto 5 dei requisiti ---

## [7] [9] Una riga per volta.
func test_nessuna_manovra() -> void:
	# Parete alta: salto e jetpack come sempre.
	var tall := SimRig.new([_block(9.0, 3.0)])
	var climbed := false
	var flew := false
	for i in 90:
		tall.step(F, J if i != 20 else 0)
		climbed = climbed or tall.s.climb != NONE
		flew = flew or tall.s.jet_on
	check(not climbed and flew, "parete alta: salto e jetpack")
	# Senza spinta, di lato, all'indietro.
	for move: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 0.4)]:
		var r := _press([_block(1.5, 3.0)], 0.0, 0.0, 0, move)
		check(r.s.climb == NONE and r.s.vel.y > 6.0, "spinta %s: salto normale" % move)
	check(_press([_block(1.5, 3.0)], 0.0, 0.0, 0, Vector2(0, 0.55)).s.climb == UP, "mezza spinta basta")
	# Senza premere il salto non si sale mai.
	var walk := SimRig.new([_block(1.0, 0.4, 1.0)])
	walk.run(200, F, S)
	check(walk.max_y < 0.05, "camminando non si sale")
	# Cima oltre 45° e parete inclinata oltre 10°.
	for deg: float in [40.0, 50.0]:
		var roof := {"kind": "crate", "pos": Vector3(0, 0, -0.5), "points": PackedVector3Array()}
		var rise := 1.5 * tan(deg_to_rad(deg))
		for x: float in [-5.0, 5.0]:
			roof.points.append_array([Vector3(x, 0, 0), Vector3(x, 1.0, 0), Vector3(x, 1.0 + rise, -1.5), Vector3(x, 0, -1.5)])
		check((_press([roof]).s.climb == UP) == (deg < 45.0), "cima inclinata di %.0f°" % deg)
	for deg: float in [8.0, 13.0]:
		var lean := {"kind": "crate", "pos": Vector3(0, 0, -0.5), "points": PackedVector3Array()}
		for x: float in [-5.0, 5.0]:
			lean.points.append_array([Vector3(x, 0, 0), Vector3(x, 1.2, -1.2 * tan(deg_to_rad(deg))), Vector3(x, 1.2, -4), Vector3(x, 0, -4)])
		check((_press([lean]).s.climb == UP) == (deg < 10.0), "parete inclinata di %.0f°" % deg)
	# Troppo alta da scavalcare, troppo sottile per starci: anche presa di spigolo.
	for x in 60:
		var r := _press([ArenaData.box("thin", Vector3(0, 0, -0.7), Vector3(6, 1.5, -0.5))], 5.0, 0.0, 0, F, Vector3(-0.6 + x * 0.02, 0.01, 0))
		check(r.s.climb == NONE, "parete da 0,2 m alta 1,5 presa a x=%.2f" % (-0.6 + x * 0.02))
	# Confini invisibili: bloccano, non offrono bordi.
	check(_press([ArenaData.boundary(Vector3(-5, 0, -4), Vector3(5, 1.0, -0.5))]).s.climb == NONE, "confine invisibile")


func test_seconda_parete_e_vuoto() -> void:
	var low := _block(0.9, 0.4)
	var r := _press([low, ArenaData.box("wall", Vector3(-20, 0, -5), Vector3(20, 6, -1.2))])
	check(r.s.climb == UP, "seconda parete a 0,3 m: ci si arrampica (%d)" % r.s.climb)
	var end := _follow(r, 0)
	check(end.state.mode == M.GROUND and end.state.pos.z > -0.81, "davanti alla seconda parete")
	r = _press([low, ArenaData.box("wall", Vector3(-20, 0, -5), Vector3(20, 6, -0.95))])
	check(r.s.climb == NONE, "seconda parete a contatto: nessuna manovra")
	# Muretto sul ciglio di una piattaforma alta 5 m.
	r = _press([ArenaData.box("platform", Vector3(-20, 0, -10), Vector3(20, 5, 10)), _block(0.9, 0.4, 0.1, 5.0)], 0.0, 0.0, 0, F, Vector3(0, 5.01, 0.0))
	check(r.s.climb == VAULT, "muretto in mezzo alla piattaforma: si scavalca")
	var deck := ArenaData.box("platform", Vector3(-20, 0, -0.9), Vector3(20, 5, 10))
	r = _press([deck, _block(0.9, 0.4, 0.1, 5.0)], 7.0, 0.0, S, F, Vector3(0, 5.01, 0.0))
	check(r.s.climb == UP, "muretto sul ciglio: ci si arrampica")
	near(_follow(r, 0, Vector2.ZERO).state.pos.y, 5.9, 0.02, "e si resta sopra")
	# Con un piano a meno di 2 m sotto il bordo invece si scavalca.
	r = _press([deck, _block(0.9, 0.4, 0.1, 5.0), _block(4.0, 5.0, 0.4)], 7.0, 0.0, S, F, Vector3(0, 5.01, 0.0))
	check(r.s.climb == VAULT, "piano 1,9 m sotto il bordo: si scavalca")


func test_luce_sopra_il_piano() -> void:
	for clear: float in [2.0, 1.2, 0.9]:
		var r := _press([_block(1.5, 3.0), ArenaData.box("roof", Vector3(-20, 1.5 + clear, -10), Vector3(20, 6, -0.5))])
		check((r.s.climb == UP) == (clear > 1.0), "luce di %.1f m" % clear)
		if r.s.climb == UP:
			var d := _follow(r, 0)
			check(d.state.crouched == (clear < 1.8), "luce di %.1f m: posa" % clear)
			near(d.state.pos.y, 1.5, 0.02, "luce di %.1f m: quota" % clear)
			r.run(30)
			check(r.s.crouched == (clear < 1.8) and not r.inside_geometry(), "luce di %.1f m: resta abbassato solo se serve" % clear)
	# Trave bassa solo sul percorso: ci si rialza appena c'è spazio.
	var r := _press([_block(0.9, 0.4), ArenaData.box("roof", Vector3(-20, 2.1, -0.95), Vector3(20, 6, -0.45))])
	check(r.s.climb == VAULT and r.s.crouched, "sotto una trave si scavalca abbassati")
	_follow(r, 0)
	r.run(40)
	check(not r.s.crouched, "poi ci si rialza")


func test_spigolo_di_una_cassa() -> void:
	var climbed := 0
	for k in 81:
		for angle: float in [-30.0, 0.0, 30.0]:
			var r := _press([ArenaData.box("crate", Vector3(-1, 0, -2.5), Vector3(1, 1.5, -0.5))], 0.0, angle, 0, F, Vector3(-1.6 + k * 0.04, 0.01, 0))
			if r.s.climb == NONE:
				continue
			climbed += 1
			var end := _follow(r, 0, Vector2.ZERO)
			r.run(30)
			check(end.state.mode == M.GROUND and r.grounded() and absf(r.s.pos.y - 1.5) < 0.02, "spigolo x=%.2f, %.0f°: appoggio stabile (%s)" % [-1.6 + k * 0.04, angle, r.s.pos])
	check(climbed > 120, "prese riuscite: %d" % climbed)


## Il salto tenuto vale una manovra sola; a raffica, una alla volta e di durata normale.
func test_una_pressione_una_manovra() -> void:
	var stairs := []
	for i in 4:
		stairs.append(ArenaData.box("crate", Vector3(-5, 0, -12), Vector3(5, 1.2 * (i + 1), -0.5 - i * 1.2)))
	var r := SimRig.new(stairs)
	var count := 0
	for i in 200:
		var was := r.s.climb
		r.step(F, J)
		count += int(was == NONE and r.s.climb != NONE)
	check(count == 1, "salto sempre tenuto: %d manovre" % count)
	near(r.s.pos.y, 1.2, 0.02, "fermo sul primo gradone")
	r.step(F)
	r.step(F, J)
	check(r.s.climb == UP, "ripremendo si riparte")
	r = SimRig.new(stairs)
	var spells: Array[int] = []
	for i in 400:
		var was := r.s.climb
		r.step(F, J if i % 2 == 0 else 0)
		if r.s.climb != NONE:
			if was == NONE:
				spells.append(0)
			spells[-1] += 1
	check(spells.size() == 4 and r.max_y > 4.78, "a raffica: %d manovre, quota %.2f" % [spells.size(), r.max_y])
	for n in spells:
		between(n, 17, LONGEST, "a raffica: durata")


# --- Precedenze ---

## [9] R37, dalla più forte.
func test_precedenze() -> void:
	var wall := [_block(1.5, 3.0)]
	# 1. Morti o a partita finita.
	for key: String in ["dead", "frozen"]:
		var r := SimRig.new(wall)
		r.s.set(key, true)
		r.step(F, J)
		check(r.s.climb == NONE and r.s.vel == Vector3.ZERO, key + ": nessuna manovra")
	# 2. In corso: arriva in fondo qualunque cosa si prema.
	var plain := _press(wall)
	var busy := _press(wall)
	while plain.s.climb != NONE:
		plain.step(F)
		busy.yaw += 0.2
		busy.step(Vector2(sin(busy.yaw), -1), [J, 0, C, S | J][busy.ticks % 4])
		check(busy.s.climb == plain.s.climb and busy.s.pos.is_equal_approx(plain.s.pos), "la manovra in corso non cambia")
	# 3. Sul muro, e nei 0,1 s seguenti, il salto è un salto dal muro.
	for coyote: bool in [false, true]:
		var r := _on_wall(2.6)
		check(r.s.mode == M.WALL, "corsa sul muro")
		if coyote:
			r.step(Vector2(0, -1), S)
			r.until(func() -> bool: return r.s.mode != M.WALL, 60, Vector2(0, -1), S)
			check(r.s.wall_coyote > 0, "appena lasciato il muro")
		r.yaw = PI * 0.5 # Verso il bordo, a portata di mano.
		r.s.pos.y = 2.2
		r.step(F, S | J)
		check(r.s.climb == NONE and r.s.vel.y > 5.0 and r.s.vel.x > 2.0, "salto dal muro (%s, %s)" % [r.s.vel, coyote])
	# 4. Nello stesso passo: vince la corsa sul muro, anche se il bordo è alla portata.
	var both := 0
	for angle: float in [0.0, 15.0, 30.0]:
		var pieces := [ArenaData.box("run_wall", Vector3(-3, 0, -60), Vector3(-RADIUS - 0.05, 9, 60)), _block(2.6, 3.0, 0.2)]
		var r := SimRig.new(pieces)
		r.s.pos = Vector3(0, 2.2, 0)
		r.s.mode = M.AIR
		r.s.coyote = 0
		r.s.prev_buttons = J
		r.yaw = deg_to_rad(angle)
		r.s.vel = Vector3(-1.0, -1.0, -6.5)
		var plan := r.sim._climbs.find(r.s, Vector3(-sin(r.yaw), 0, -cos(r.yaw)), false)
		r.step(F, S | J)
		if plan != null:
			both += 1
			check(r.s.mode == M.WALL and r.s.climb == NONE, "a %.0f°: vince la corsa sul muro" % angle)
	check(both > 0, "caso ambiguo provato %d volte" % both)
	# 5-6. La manovra prima del salto: niente stacco, niente carburante, niente jetpack.
	var r := _press(wall)
	check(r.s.climb == UP and r.s.vel.y < 6.5 and r.s.fuel == 1.0 and not r.s.jet_on and r.s.jump_buffer == 0, "né salto né jetpack")
	# Oltre un bordo da meno di 0,1 s: presa, non salto.
	r = _fly(0.6, -0.5)
	r.s.prev_buttons = 0
	r.s.coyote = 5
	r.step(F, J)
	check(r.s.climb == UP, "entro 0,1 s da un bordo la manovra viene prima del salto")
	# Salto prenotato prima di atterrare.
	r = SimRig.new([_block(1.5, 3.0)])
	r.s.pos.y = 0.2
	r.s.mode = M.AIR
	r.s.coyote = 0
	r.s.fuel = 0.0
	r.s.vel = Vector3(0, -4, 0)
	r.step(F, J)
	check(r.s.climb == NONE, "a 0,2 m da terra il bordo è fuori portata")
	r.run(5, F)
	check(r.s.climb == UP, "la pressione prenotata diventa una manovra all'atterraggio")
	# Salto e "abbassati" insieme.
	check(_press(wall, 5.0, 0.0, C).s.climb == UP, "salto e abbassati insieme: vince il salto")
	# Da scivolata e da abbassati.
	r = SimRig.new([_block(0.9, 0.4, 6.0)])
	r.until(func() -> bool: return r.s.pos.z < -4.0, 200, F, S)
	r.step(F, S | C)
	check(r.until(func() -> bool: return r.s.pos.z < -5.7, 60, F, S | C) and r.s.mode == M.SLIDE, "in scivolata")
	r.step(F, S | J)
	check(r.s.climb == VAULT, "dalla scivolata si scavalca")
	r = SimRig.new([_block(1.5, 3.0)])
	r.run(10, Vector2.ZERO, C)
	r.step(F, C | J)
	check(r.s.climb == UP and not r.s.crouched, "da abbassati ci si alza e si sale")


## Corsa su un muro a sinistra (x < -0,45) alto `height`.
func _on_wall(height: float) -> SimRig:
	var r := SimRig.new([ArenaData.box("run_wall", Vector3(-3, 0, -60), Vector3(-1.0, height, 60))], Vector3(0, 0.01, 0))
	r.yaw = deg_to_rad(20)
	r.run(40, F, S)
	r.step(F, S | J)
	r.until(func() -> bool: return r.s.mode == M.WALL, 60, F, S)
	return r


## Un salto premuto negli ultimi 0,1 s parte appena in piedi; "abbassati" durante lo scavalcamento
## vale come in volo. Arrampicarsi azzera il conto dei muri, scavalcare no.
func test_comandi_durante_la_manovra() -> void:
	for early: int in [3, 12]:
		var r := _press([_block(1.5, 3.0)])
		r.until(func() -> bool: return r.s.climb_ticks <= early, 60, F)
		r.step(F, J)
		_follow(r, 0, F)
		r.step(F)
		check((r.s.vel.y > 5.0) == (early == 3), "salto premuto %d passi prima della fine" % early)
	var slide := SimRig.new([_block(0.9, 0.4, 6.0)])
	slide.until(func() -> bool: return slide.s.pos.z < -5.6, 200, F, S)
	slide.step(F, S | J)
	slide.run(5, F, S)
	slide.step(F, S | C)
	_follow(slide, 0, F, S)
	slide.until(func() -> bool: return slide.s.mode != M.AIR, 60, F, S)
	slide.step(F, S)
	check(slide.s.mode == M.SLIDE, "abbassati premuto scavalcando: scivola all'atterraggio")
	for e: Array in [[0.9, 0.4, 2], [1.5, 3.0, 0]]:
		var r := SimRig.new([_block(e[0], e[1])])
		r.s.wall_runs = 2
		r.s.last_wall_n = Vector3.RIGHT
		r.s.pos.y = 0.3
		r.s.mode = M.AIR
		r.s.coyote = 0
		r.s.vel = Vector3(0, -1, 0)
		r.s.prev_buttons = J
		r.step(F, J)
		if r.s.climb == NONE: # Troppo in basso per la presa: dalla quota giusta.
			r.s.pos.y = e[0] - 0.5
			r.step(F, J)
		var d := _follow(r, 0, F)
		check(d.kind != NONE and d.state.wall_runs == e[2], "altezza %.1f: corse contate dopo la manovra %d" % [e[0], d.state.wall_runs])


# --- Niente furti di comandi ---

## [8] Stessi comandi con le manovre attive e disattivate: traiettorie identiche.
func test_traiettorie_identiche() -> void:
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for name: String in ["campo aperto", "parete alta", "corridoio", "senza spinta", "senza salto"]:
		for k in 6:
			rng.seed = hash(name) + k
			var rigs: Array[SimRig] = []
			for on: bool in [true, false]:
				var r: SimRig
				match name:
					"campo aperto": r = SimRig.new()
					"parete alta": r = SimRig.new([_block(6.0, 3.0, 2.0)])
					"corridoio": r = SimRig.arena(Vector3(-13, 0.01, -8.45))
					_: r = SimRig.new([_block(1.4, 2.0, 0.05), ArenaData.box("low", Vector3(2, 0, -5), Vector3(2.4, 0.9, 20))])
				if not on:
					r.cfg.climb_height = 0.0
					r.cfg.climb_air_height = 0.0
				rigs.append(r)
			var driver := MixedDriver.new(k + 50)
			var move := F
			var buttons := 0
			var yaw := 0.0
			for i in 900:
				var c: PlayerCmd
				if name == "corridoio":
					# Avanti e indietro tra le due pareti con corse e salti sul muro.
					driver._route = [Vector3(-13, 0, -8.45), Vector3(13, 0, -8.45), Vector3(13, 0, -5.55), Vector3(-13, 0, -5.55)]
					c = driver.next(rigs[0].s)
				else:
					if i % 15 == 0:
						move = Vector2(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1))
						buttons = rng.randi() & (S | C | J)
						yaw += rng.randf_range(-0.6, 0.6) if name != "parete alta" else 0.0
					if name == "senza spinta":
						# Vicino agli ostacoli, mai verso di loro: ci si allontana o si sta fermi.
						move = Vector2(0, -1) if i % 60 < 5 else Vector2.ZERO
						yaw = 0.0
					elif name == "senza salto":
						buttons &= ~J
					c = PlayerCmd.make(move, yaw, 0.0, buttons ^ (J if i % 7 == 0 and name != "senza salto" else 0))
				for r in rigs:
					r.sim.step(r.s, c)
				seen[rigs[0].s.mode] = true
				if not check(rigs[0].s.pos == rigs[1].s.pos and rigs[0].s.vel == rigs[1].s.vel and rigs[0].s.mode == rigs[1].s.mode and rigs[0].s.fuel == rigs[1].s.fuel,
						"%s, seme %d, passo %d: traiettoria diversa (%s, manovra %d)" % [name, k, i, rigs[0].s.pos, rigs[0].s.climb]):
					break
	check(seen.size() == 4, "stati attraversati: %s" % [seen.keys()])


# --- Ricerca casuale ---

## [6] [20] 10.000 tentativi: mai dentro la geometria, mai oltre una parete insuperabile, mai
## bloccati; ogni ricerca entro 12 interrogazioni, al massimo due se davanti non c'è nulla.
func test_ricerca_casuale() -> void:
	var rng := RandomNumberGenerator.new()
	var counts := {VAULT: 0, UP: 0}
	var most := 0
	var bad := 0
	for room in 40:
		rng.seed = 900 + room
		# Una parete da 0,2 m che nessuno supera divide la stanza; ostacoli da ogni parte.
		var pieces := [ArenaData.box("divide", Vector3(-12, 0, -0.1), Vector3(12, 30, 0.1)),
				ArenaData.boundary(Vector3(-13, 0, -13), Vector3(-12, 30, 13)), ArenaData.boundary(Vector3(12, 0, -13), Vector3(13, 30, 13)),
				ArenaData.boundary(Vector3(-13, 0, -13), Vector3(13, 30, -12)), ArenaData.boundary(Vector3(-13, 0, 12), Vector3(13, 30, 13))]
		var spots: Array[Vector3] = []
		for n in 14:
			var at := Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10))
			var h := rng.randf_range(0.3, 2.2)
			spots.append(at + Vector3(0, h, 0))
			var size: Vector3 = [Vector3(2, h, 2), Vector3(rng.randf_range(0.3, 4), h, rng.randf_range(0.2, 0.8)), Vector3(0.2, h, 3)][n % 3]
			var piece := ArenaData.box("crate", at - Vector3(size.x, 0, size.z) * 0.5, at + Vector3(size.x * 0.5, h, size.z * 0.5))
			if n % 4 == 3:
				piece.rot = Vector3(0, rng.randf() * TAU, 0)
			pieces.append(piece)
			if n % 5 == 0: # Soffitto con poca luce sopra.
				var gap := rng.randf_range(0.7, 2.2)
				pieces.append(ArenaData.box("roof", at + Vector3(-1.5, h + gap, -1.5), at + Vector3(1.5, h + gap + 0.5, 1.5)))
		var r := SimRig.new(pieces)
		var tries := 0
		while tries < 250:
			var spot := spots[rng.randi() % spots.size()]
			var away := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
			r.s = PlayerState.new()
			r.s.pos = Vector3(spot.x, 0, spot.z) + away * rng.randf_range(0.4, 2.6) + Vector3(0, rng.randf_range(0.01, spot.y + 0.3) if rng.randf() < 0.5 else 0.01, 0)
			if absf(r.s.pos.x) > 11.5 or absf(r.s.pos.z) > 11.5 or absf(r.s.pos.z) < 0.55 or r.inside_geometry():
				continue
			tries += 1
			var side := signf(r.s.pos.z)
			r.yaw = atan2(away.x, away.z) + rng.randfn() * 0.5
			r.s.vel = Vector3(rng.randf_range(-7, 7), rng.randf_range(-8, 6), rng.randf_range(-7, 7))
			r.s.fuel = float(rng.randi() % 2)
			var held := rng.randi() & (S | C)
			var move := Vector2(rng.randf_range(-0.5, 0.5), 1)
			var stuck := 0
			for i in 60:
				if i % 12 == 11:
					held = rng.randi() & (S | C)
					r.yaw += rng.randfn() * 0.4
				var wish := (Vector3(cos(r.yaw), 0, -sin(r.yaw)) * move.x + Vector3(-sin(r.yaw), 0, -cos(r.yaw)) * move.y).limit_length()
				if r.s.climb == NONE:
					var before := r.world.queries
					r.sim._climbs.find(r.s, wish, r.s.mode in [M.GROUND, M.SLIDE])
					most = maxi(most, r.world.queries - before)
				var was := r.s.climb
				var from := r.s.pos
				r.step(move, held | (J if rng.randf() < 0.7 else 0))
				if was == NONE and r.s.climb != NONE:
					counts[r.s.climb] += 1
				stuck = stuck + 1 if r.s.climb != NONE else 0
				var moved := from.distance_to(r.s.pos)
				if stuck > LONGEST or r.inside_geometry() or signf(r.s.pos.z) != side or absf(r.s.pos.x) > 11.7 or absf(r.s.pos.z) > 11.7 \
						or ((was != NONE or r.s.climb != NONE) and moved > 0.2) or r.s.pos.y < -0.01:
					bad += 1
					if bad < 6:
						check(false, "stanza %d, tentativo %d, passo %d: %s da %s, manovra %d da %d passi, dentro %s" % [room, tries, i, r.s.pos, from, r.s.climb, stuck, r.inside_geometry()])
					break
	check(bad == 0, "%d tentativi sbagliati" % bad)
	check(counts[VAULT] > 500 and counts[UP] > 1500, "manovre avviate: %s" % counts)
	check(most <= 12, "interrogazioni per ricerca: %d" % most)
	note("10.000 tentativi: %d scavalcamenti, %d arrampicate; al massimo %d interrogazioni per ricerca" % [counts[VAULT], counts[UP], most])
	var r := SimRig.new()
	r.s.pos.y = 1.0
	for flying: bool in [true, false]:
		var before := r.world.queries
		r.sim._climbs.find(r.s, Vector3.FORWARD, not flying)
		check(r.world.queries - before == (2 if flying else 1), "nulla davanti: %d interrogazioni" % (r.world.queries - before))


# --- Vuoto da 28 m ---

## [10] La ricerca senza muro si ripete cercando la presa sul bordo opposto, con il salto tenuto
## all'arrivo: nessun successo.
func test_vuoto_cercando_la_presa() -> void:
	var rig := SimRig.arena(Vector3(-28, 4.01, -15.5))
	var rng := RandomNumberGenerator.new()
	var best_all := -INF
	for round_ in 5:
		rng.seed = 40 + round_
		var best := -INF
		var best_p := []
		for k in 1500:
			var p: Array
			if k < 500:
				p = [rng.randf_range(-21, -19.65), rng.randi_range(0, 6), rng.randf_range(0.0, 2.0), rng.randi_range(4, 60), rng.randi_range(1, 60), rng.randi_range(1, 25)]
				if round_ == 0 and k == 0:
					p = [-19.6457, 4, 0.2842, 12, 10, 5]
			else:
				p = [clampf(best_p[0] + rng.randfn() * 0.1, -22, -19.6), clampi(best_p[1] + rng.randi_range(-1, 1), 0, 6), maxf(best_p[2] + rng.randfn() * 0.2, 0.0),
						clampi(best_p[3] + rng.randi_range(-3, 3), 3, 80), clampi(best_p[4] + rng.randi_range(-2, 2), 1, 60), clampi(best_p[5] + rng.randi_range(-2, 2), 1, 40)]
			var x := _reach_for_edge(rig, p)
			if x > best:
				best = x
				best_p = p
		best_all = maxf(best_all, best)
	check(best_all < 7.35, "nessuna presa sul bordo opposto (x massima %.2f)" % best_all)
	between(best_all + 20.0, 21.0, 23.0, "metri dal bordo a quota di presa, abbastanza lenti")
	note("cercando la presa: %.2f m dal bordo, per aggrapparsi ne servono 27,35" % (best_all + 20.0))


## Punto più lontano a cui i piedi sono ancora entro 0,75 m dal bordo e la caduta entro 6 m/s;
## INF se la presa riesce.
func _reach_for_edge(rig: SimRig, p: Array) -> float:
	rig.place(Vector3(-29.5, 4.01, -15.5))
	rig.face(Vector3.RIGHT)
	var b := S
	if p[2] > 0.05:
		rig.until(func() -> bool: return rig.s.pos.x > p[0] - p[2], 200, F, S)
		b = S | C
	rig.until(func() -> bool: return rig.s.pos.x > p[0], 200, F, b)
	rig.run(p[1], F, b)
	rig.step(F, S | J)
	var best := -INF
	for i in 330:
		rig.step(F, S | (J if rig.s.pos.x > 6.0 or i >= p[3] and (i - p[3]) % (p[4] + p[5]) < p[4] else 0))
		if rig.s.wall_runs > 0:
			return -INF
		if rig.s.pos.x > 7.0 and (rig.s.climb != NONE or rig.grounded()):
			return INF
		if rig.s.pos.y >= 3.25 and rig.s.vel.y >= -6.0:
			best = maxf(best, rig.s.pos.x)
		if rig.grounded() or rig.s.pos.y < 3.25 and rig.s.vel.y < 0.0 and rig.s.fuel < 0.1 and not rig.s.jet_on:
			break
	return best


# --- Armi ---

## [11] Sparo premuto in ogni passo: nessun colpo durante la manovra, uno solo al primo passo dopo.
func test_sparo_durante() -> void:
	for w in 3:
		for kind: Array in [[0.9, 0.4], [1.5, 3.0]]:
			var length := _follow(_press([_block(kind[0], kind[1])], 5.0), 0).ticks
			for k in length + 1:
				var r := SimRig.new([_block(kind[0], kind[1])])
				r.s.weapon = w
				r.s.vel = Vector3(0, 0, -5)
				var shots: Array[int] = []
				for i in length + 40:
					r.step(F, (J if i == 0 else 0) | (FIRE if i == k else 0))
					check(r.sim.shot == null or r.s.climb == NONE and i > length - 1, "arma %d: nessun colpo durante" % w)
					if r.sim.shot != null:
						shots.append(i)
				# Il passo `length` è quello in cui la manovra finisce: il colpo parte in quello dopo.
				check(shots == [length + 1], "arma %d, sparo premuto al passo %d di %d: colpi ai passi %s" % [w, k, length, shots])


## [11] Sparo e mira tenuti, ricarica e cambio, prima e durante: tempi invariati.
func test_armi_a_cavallo_della_manovra() -> void:
	for w in 3:
		var def := GameConfig.new().weapons[w]
		# Tenuti da prima: niente mira e niente colpi durante, poi riprendono da soli.
		var r := SimRig.new([_block(1.5, 3.0, 0.2)])
		r.s.weapon = w
		var last := -1000
		var after := 0
		var climbed := 0
		for i in 160:
			r.step(Vector2.ZERO if i < 60 else F, AIM | FIRE | (J if i >= 60 else 0))
			if r.s.climb != NONE:
				climbed += 1
				check(r.sim.shot == null, "arma %d: nessun colpo" % w)
			if climbed > 8 and r.s.climb != NONE and def.aim_ticks <= 12:
				check(r.s.aim < def.aim_ticks, "arma %d: la mira si chiude" % w)
			if r.sim.shot != null:
				check(i - last >= def.interval_ticks, "arma %d: cadenza %d passi, minimo %d" % [w, i - last, def.interval_ticks])
				last = i
				after += int(climbed > 0)
		check(climbed > 0 and r.s.aim == def.aim_ticks, "arma %d: la mira tenuta riprende da sola" % w)
		check(after > 0 if def.automatic else after == 0, "arma %d: colpi dopo la manovra tenendo premuto: %d" % [w, after])
		# Ricarica e cambio, chiesti prima, durante o all'ultimo passo.
		for at: int in [0, 5, 10, 25]:
			for swap: bool in [false, true]:
				var times := []
				for climb: bool in [true, false]:
					var q := SimRig.new([_block(1.5, 3.0)])
					q.s.weapon = w
					q.s.used = 1 << w * 8
					var done := -1
					for i in 400:
						var c := PlayerCmd.make(F if climb else Vector2.ZERO, 0, 0, (J if climb and i == 2 else 0) | (PlayerCmd.RELOAD if i == at and not swap else 0), (w + 1) % 3 + 1 if swap and i >= at else 0)
						q.sim.step(q.s, c)
						if i > at and done < 0 and q.s.reload == 0 and q.s.draw == 0:
							done = i
					check(q.s.weapon == ((w + 1) % 3 if swap else w) and (swap or q.s.used == 0), "arma %d: richiesta eseguita" % w)
					times.append(done)
				check(times[0] == times[1], "arma %d, richiesta al passo %d: finisce al passo %d, senza manovra al %d" % [w, at, times[0], times[1]])


## [11] Morte e fine partita in ogni passo: la manovra si annulla e non lascia residui.
func test_morte_e_fine_partita() -> void:
	for death: bool in [true, false]:
		for k in 26:
			var d := Duel.new(2, [_block(1.5, 3.0)])
			var id := d.ids[0]
			d.place(id, Vector3(0, 0.002, 0))
			d.orders[id] = func(_p: GameServer.Player) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, J)
			var s := d.player(id).state
			d.run(1)
			check(s.climb == UP, "in manovra")
			d.run(k)
			var climbing := s.climb != NONE
			if death:
				d.server._die(d.player(id), d.player(d.ids[1]), Protocol.Hit.new())
			else:
				d.server._end_match()
			check(s.climb == NONE and s.climb_ticks == 0 and s.vel == Vector3.ZERO, "passo %d: fermo sul posto (%s)" % [k, climbing])
			var at := s.pos
			d.run(10)
			check(s.pos == at and s.climb == NONE, "passo %d: resta lì" % k)
			d.server._respawn(d.player(id))
			var clean := PlayerState.new()
			for key: String in ["climb", "climb_to", "climb_dir", "climb_arc", "climb_ticks", "impact", "impact_ticks", "vel", "crouched", "fire_buffer", "jump_buffer"]:
				check(s.get(key) == clean.get(key), "ricomparso: %s pulito" % key)
			d.server.close()


# --- Stato ---

## [12] Scritto e riletto in ogni passo, lo stato continua in modo identico; i valori assurdi si rifiutano.
func test_stato_scritto_e_riletto() -> void:
	for e: Array in [[0.9, 0.4, 7.0, 0.0], [1.5, 3.0, 2.0, 20.0], [1.9, 3.0, 0.0, 0.0]]:
		var whole := _press([_block(e[0], e[1])], e[2], e[3])
		var length := whole.s.climb_ticks
		for k in length + 3:
			var buf := PackedByteArray()
			buf.resize(PlayerState.BYTES)
			whole.s.write(buf, 0)
			var twin := PlayerState.read(buf, 0)
			if not check(twin != null and twin.nearly_equals(whole.s), "passo %d: riletto uguale" % k):
				continue
			var a := whole.s.copy()
			for i in 40:
				var c := PlayerCmd.make(F, whole.yaw, 0.0, J if i == 20 else 0)
				whole.sim.step(a, c)
				whole.sim.step(twin, c)
				if not check(a.pos == twin.pos and a.vel == twin.vel and a.climb == twin.climb and a.climb_ticks == twin.climb_ticks, "passo %d+%d: stesso seguito" % [k, i]):
					break
			whole.step(F)
	var s := _press([_block(1.5, 3.0)]).s
	for bad: Array in [["climb_to", Vector3(NAN, 0, 0)], ["climb_to", Vector3(1e6, 0, 0)], ["climb_dir", Vector2(3, 0)], ["climb_dir", Vector2.ZERO], ["climb_arc", Vector2(INF, 0)], ["climb_ticks", 0], ["climb", 3]]:
		var q := s.copy()
		q.set(bad[0], bad[1])
		var buf := PackedByteArray()
		buf.resize(PlayerState.BYTES)
		q.write(buf, 0)
		check(PlayerState.read(buf, 0) == null, "%s = %s: rifiutato" % bad)
	check(PlayerState.BYTES <= 111 + 32, "al massimo 32 byte in più")
