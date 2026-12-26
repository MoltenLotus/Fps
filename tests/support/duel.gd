class_name Duel
extends RefCounted
## Partita sul server tra partecipanti comandati dalla prova, su un piano libero: nessuna rete,
## nessuna compensazione. I partecipanti sono bot con un cervello scritto qui.

var server: GameServer
var ids: Array[int] = []
var orders := {} ## id -> Callable(GameServer.Player) -> PlayerCmd


class Puppet:
	extends BotBrain
	var duel: WeakRef

	func think(view: BotView) -> PlayerCmd:
		var d: Duel = duel.get_ref()
		var order: Callable = d.orders.get(view.id, Callable())
		return order.call(d.server.players[view.id]) if order.is_valid() else PlayerCmd.new()


## `count` partecipanti in fila lungo X, lontani tra loro; partita già iniziata, senza protezione.
func _init(count := 2, pieces: Array = []) -> void:
	server = GameServer.new([] as Array[Transport], count)
	server.brain_factory = func(_difficulty: int, _seed: int) -> BotBrain:
		var p := Puppet.new()
		p.duel = weakref(self)
		return p
	var all := pieces + [ArenaData.box("floor", Vector3(-200, -1, -200), Vector3(200, 0, 200))]
	server.world = SimWorld.new(all, server.cfg)
	server.sim = PlayerSim.new(server.world, server.cfg)
	server.combat = Combat.new(server.world, server.cfg)
	run(1)
	ids.assign(server.players.keys())
	ids.sort()
	for i in ids.size():
		place(ids[i], Vector3(i * 20.0, 0.002, 100))
	run(3)


func player(id: int) -> GameServer.Player:
	return server.players[id]


## Fermo a terra in un punto, con tutto pieno e senza protezione.
func place(id: int, at: Vector3) -> void:
	var p := player(id)
	var weapon := p.state.weapon
	p.state.respawn(at)
	p.state.weapon = weapon
	p.state.mode = PlayerState.Mode.GROUND
	p.state.prev_buttons = 0
	p.state.fire_lock = false
	p.track.clear()
	p.hp = server.cfg.max_hp
	p.protection = 0


func run(n: int) -> void:
	for i in n:
		server.tick()


## Comando che guarda un punto dagli occhi, compensando il rinculo.
static func look(s: PlayerState, cfg: GameConfig, at: Vector3, buttons := 0, move := Vector2.ZERO, weapon := 0) -> PlayerCmd:
	var d := (at - s.eyes(cfg)).normalized()
	return PlayerCmd.make(move, atan2(-d.x, -d.z) - deg_to_rad(s.recoil.x), asin(d.y) - deg_to_rad(s.recoil.y), buttons, weapon)


## Ordine: mira a una parte di `victim` tenendo `buttons` (da premere e rilasciare se `pulse`).
func attack(id: int, victim: int, head := false, buttons := PlayerCmd.FIRE, pulse := false) -> void:
	orders[id] = func(p: GameServer.Player) -> PlayerCmd:
		var v := player(victim).state
		var zone := HitZones.head(v.low(), server.cfg) if head else HitZones.chest(v.low(), server.cfg)
		var b := buttons if not pulse or p.state.prev_buttons & PlayerCmd.FIRE == 0 else buttons & ~PlayerCmd.FIRE
		return look(p.state, server.cfg, v.pos + zone, b)
