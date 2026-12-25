class_name ENetClient
extends Transport

var host := ENetConnection.new()
var _peer: ENetPacketPeer
var _closed := false


func open(address: String, port: int) -> Error:
	var err := host.create_host(1, 2)
	if err != OK:
		return err
	_peer = host.connect_to_host(address, port, 2)
	return OK if _peer != null else ERR_CANT_CONNECT


func poll() -> Array:
	var out: Array = []
	if _closed:
		return out
	for i in 4096:
		var ev: Array = host.service(0)
		match ev[0]:
			ENetConnection.EVENT_CONNECT:
				_peer.throttle_configure(5000, 32, 0)
				out.append([Ev.CONNECTED, 0, PackedByteArray()])
			ENetConnection.EVENT_RECEIVE:
				out.append([Ev.DATA, 0, _peer.get_packet()])
			ENetConnection.EVENT_DISCONNECT:
				_peer = null
				out.append([Ev.CLOSED, 0, PackedByteArray()])
			_:
				break
	return out


func send(_conn: int, data: PackedByteArray, reliable: bool) -> void:
	if not _closed and _peer != null and _peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		_peer.send(0 if reliable else 1, data,
				ENetPacketPeer.FLAG_RELIABLE if reliable else ENetPacketPeer.FLAG_UNSEQUENCED)


func close() -> void:
	if _closed:
		return
	_closed = true
	if _peer != null:
		_peer.peer_disconnect_now()
	host.flush()
	host.destroy()
