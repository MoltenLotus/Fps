class_name ENetServer
extends Transport
## Lato server su UDP/ENet. Solo byte grezzi: nessuna RPC, nessun oggetto dalla rete.

const MAX_CONNECTIONS := 24 ## Oltre i giocatori, per poter rispondere "Partita piena".

var host := ENetConnection.new()
var _peers := {} ## conn -> ENetPacketPeer
var _ids := {} ## istanza del peer -> conn
var _next := 1


func listen(port: int, address := "*") -> Error:
	return host.create_host_bound(address, port, MAX_CONNECTIONS, 2)


func poll() -> Array:
	var out: Array = []
	for i in 4096:
		var ev: Array = host.service(0)
		match ev[0]:
			ENetConnection.EVENT_CONNECT:
				var peer: ENetPacketPeer = ev[1]
				_peers[_next] = peer
				# Niente scarti volontari di ENet quando la latenza varia.
				peer.throttle_configure(5000, 32, 0)
				_ids[peer.get_instance_id()] = _next
				out.append([Ev.CONNECTED, _next, PackedByteArray()])
				_next += 1
			ENetConnection.EVENT_RECEIVE:
				var peer: ENetPacketPeer = ev[1]
				var data := peer.get_packet()
				var conn: int = _ids.get(peer.get_instance_id(), 0)
				if conn != 0:
					out.append([Ev.DATA, conn, data])
			ENetConnection.EVENT_DISCONNECT:
				var conn: int = _ids.get(ev[1].get_instance_id(), 0)
				if conn != 0:
					_forget(conn)
					out.append([Ev.CLOSED, conn, PackedByteArray()])
			_:
				break
	return out


func _forget(conn: int) -> void:
	_ids.erase(_peers[conn].get_instance_id())
	_peers.erase(conn)


func send(conn: int, data: PackedByteArray, reliable: bool) -> void:
	if _peers.has(conn):
		_peers[conn].send(0 if reliable else 1, data,
				ENetPacketPeer.FLAG_RELIABLE if reliable else ENetPacketPeer.FLAG_UNSEQUENCED)


func drop(conn: int) -> void:
	if _peers.has(conn):
		_peers[conn].peer_disconnect_later()
		_forget(conn)


func close() -> void:
	for conn: int in _peers:
		_peers[conn].peer_disconnect_now()
	_peers.clear()
	_ids.clear()
	host.flush()
	host.destroy()
