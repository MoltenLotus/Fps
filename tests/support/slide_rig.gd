class_name SlideRig
extends AppRig
## Applicazione vera su un piano di prova, avanzata a passi da qui: input con eventi di
## tastiera o pad, partita locale oppure con rete disturbata. Conta le scivolate viste da
## client e server.

const MODE := PlayerState.Mode

var pad := true
var link: MemoryLink
var starts := 0
var server_starts := 0
var worst_correction := 0.0
var ticks := 0
var start_tick := 0 ## Ultima scivolata: passo e punto da cui è partita.
var start_pos := Vector3.ZERO
var _was := MODE.GROUND
var _server_was := MODE.GROUND


func begin(pad_: bool, pieces: Array = [], rtt := 0.0, jitter := 0.0, loss := 0.0, seed_ := 1) -> void:
	pad = pad_
	app.set_physics_process(false)
	app.stop_game()
	app.player_input.release_all()
	link = MemoryLink.new()
	var s := Session.new()
	s.server = GameServer.new([link] as Array[Transport])
	s.client = GameClient.new(link.connect_client(NetSim.new(rtt * 0.5, jitter, loss, seed_), NetSim.new(rtt * 0.5, jitter, loss, seed_ + 1)))
	app.session = s
	while app.view == null:
		run(1)
	var all := pieces + [ArenaData.box("floor", Vector3(-200, -1, -200), Vector3(200, 0, 200))]
	s.server.sim = PlayerSim.new(SimWorld.new(all, s.server.cfg), s.server.cfg)
	s.client.sim = PlayerSim.new(SimWorld.new(all, s.client.cfg), s.client.cfg)
	s.server.players[s.client.id].state.respawn(Vector3(0, 0.01, 0))
	run(40)
	app.player_input.yaw = 0.0
	starts = 0
	server_starts = 0
	worst_correction = 0.0


func run(n: int) -> void:
	for i in n:
		link.now_ms += 1000.0 / 60.0
		app._physics_process(1.0 / 60.0)
		var c := app.session.client
		ticks += 1
		if c.state.mode == MODE.SLIDE and _was != MODE.SLIDE:
			starts += 1
			start_tick = ticks - 1
			start_pos = c.previous_pos
		_was = c.state.mode
		worst_correction = maxf(worst_correction, c.last_correction)
		if app.session.server.players.has(c.id):
			var m: PlayerState.Mode = app.session.server.players[c.id].state.mode
			server_starts += int(m == MODE.SLIDE and _server_was != MODE.SLIDE)
			_server_was = m


func until(cond: Callable, limit := 200) -> bool:
	for i in limit:
		if cond.call():
			return true
		run(1)
	return cond.call()


func on_ground() -> bool:
	return state().mode in [MODE.GROUND, MODE.SLIDE]


func forward(on: bool) -> void:
	if pad:
		axis(JOY_AXIS_LEFT_Y, -1.0 if on else 0.0)
	else:
		key(KEY_W, on)


## Sul pad è un interruttore: una sola pressione, mai ripetuta dalle prove.
func sprint() -> void:
	if pad:
		button(JOY_BUTTON_LEFT_STICK, true)
		run(3)
		button(JOY_BUTTON_LEFT_STICK, false)
	else:
		key(KEY_SHIFT, true)


func jump(on: bool) -> void:
	if pad:
		button(JOY_BUTTON_A, on)
	else:
		key(KEY_SPACE, on)


func crouch(on: bool) -> void:
	if pad:
		button(JOY_BUTTON_B, on)
	else:
		key(KEY_CTRL, on)


## Tocco lungo `ticks` passi; 0 = premuto e rilasciato tra due passi.
func tap_crouch(ticks := 0) -> void:
	crouch(true)
	run(ticks)
	crouch(false)


## Rincorsa in sprint.
func start_sprint() -> void:
	forward(true)
	run(5)
	sprint()
	run(25)


func take_off() -> void:
	jump(true)
	run(1)
	jump(false)


func release() -> void:
	forward(false)
	jump(false)
	crouch(false)
	if not pad:
		key(KEY_SHIFT, false)
