class_name Lan
extends RefCounted
## Partita completa in memoria con rete disturbata e tempo simulato (accelerato).

var link := MemoryLink.new()
var server: GameServer
var clients: Array[GameClient] = []
var ends: Array = []


func _init() -> void:
	server = GameServer.new([link] as Array[Transport])


func join(rtt := 0.0, jitter := 0.0, loss := 0.0, version := Protocol.VERSION) -> GameClient:
	var k := clients.size() * 2 + 1
	var end := link.connect_client(NetSim.new(rtt * 0.5, jitter, loss, k), NetSim.new(rtt * 0.5, jitter, loss, k + 1))
	var c := GameClient.new(end)
	c.hello_version = version
	clients.append(c)
	ends.append(end)
	return c


## `source`: Callable(indice, client) -> PlayerCmd. Senza, comandi neutri.
func run(ticks: int, source := Callable(), after := Callable()) -> void:
	for i in ticks:
		link.now_ms += 1000.0 / 60.0
		for k in clients.size():
			var cmd: PlayerCmd = source.call(k, clients[k]) if source.is_valid() else PlayerCmd.new()
			if cmd != null:
				clients[k].tick(cmd)
		server.tick()
		if after.is_valid():
			after.call()


func player(c: GameClient) -> GameServer.Player:
	return server.players.get(c.id)


func close() -> void:
	for c in clients:
		c.leave()
	server.close()
