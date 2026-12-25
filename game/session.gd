class_name Session
extends RefCounted
## Una partita vista da questo computer: solo client, oppure client più server locale.

var client: GameClient
var server: GameServer
var port := 0
var online := false


## Server locale raggiungibile solo in memoria: nessuna porta aperta.
static func solo() -> Session:
	var link := MemoryLink.new()
	var s := Session.new()
	s.server = GameServer.new([link] as Array[Transport])
	s.client = GameClient.new(link.connect_client())
	return s


## Null se la porta è occupata.
static func hosting(port_ := GameConfig.PORT) -> Session:
	var net := ENetServer.new()
	if net.listen(port_) != OK:
		return null
	var link := MemoryLink.new()
	var s := Session.new()
	s.port = port_
	s.online = true
	s.server = GameServer.new([link, net] as Array[Transport])
	s.client = GameClient.new(link.connect_client())
	return s


## Null se il collegamento non può nemmeno iniziare.
static func joining(address: String, port_ := GameConfig.PORT) -> Session:
	var net := ENetClient.new()
	if net.open(address, port_) != OK:
		return null
	var s := Session.new()
	s.port = port_
	s.online = true
	s.client = GameClient.new(net)
	return s


func tick(cmd: PlayerCmd) -> void:
	client.tick(cmd)
	if server != null:
		server.tick()


func close() -> void:
	client.leave()
	if server != null:
		server.close()
		server = null
