class_name UdpRelay
extends RefCounted
## Intermediario UDP reale tra client e server: ritarda, mescola e perde i pacchetti,
## compresi quelli di servizio di ENet. Conta il traffico di ogni client.

const HEADERS := 28 ## IPv4 + UDP

class Leg:
	var peer: PacketPeerUDP ## verso il client
	var upstream := PacketPeerUDP.new()
	var up: NetSim
	var down: NetSim
	var bytes_up := 0
	var bytes_down := 0
	var since := 0.0

var _server := UDPServer.new()
var _legs: Array[Leg] = []
var _to := 0
var _args: Array


func _init(port: int, to: int, rtt: float, jitter: float, loss: float) -> void:
	_server.listen(port, "127.0.0.1")
	_to = to
	_args = [rtt * 0.5, jitter, loss]


## Cambia la perdita sui collegamenti già aperti.
func set_loss(loss: float) -> void:
	_args[2] = loss
	for leg in _legs:
		leg.up.loss = loss
		leg.down.loss = loss


func pump() -> void:
	_server.poll()
	var now := Time.get_ticks_usec() / 1000.0
	while _server.is_connection_available():
		var leg := Leg.new()
		leg.peer = _server.take_connection()
		leg.upstream.connect_to_host("127.0.0.1", _to)
		var k := _legs.size() * 2 + 11
		leg.up = NetSim.new(_args[0], _args[1], _args[2], k)
		leg.down = NetSim.new(_args[0], _args[1], _args[2], k + 1)
		leg.since = now
		_legs.append(leg)
	for leg in _legs:
		while leg.peer.get_available_packet_count() > 0:
			var p := leg.peer.get_packet()
			leg.bytes_up += p.size() + HEADERS
			leg.up.push(now, p)
		while leg.upstream.get_available_packet_count() > 0:
			var p := leg.upstream.get_packet()
			leg.bytes_down += p.size() + HEADERS
			leg.down.push(now, p)
		for p: PackedByteArray in leg.up.pop(now):
			leg.upstream.put_packet(p)
		for p: PackedByteArray in leg.down.pop(now):
			leg.peer.put_packet(p)


func report() -> Dictionary:
	var now := Time.get_ticks_usec() / 1000.0
	var out := []
	for leg in _legs:
		var ms := now - leg.since
		out.append({"up_kbit": leg.bytes_up * 8 / ms, "down_kbit": leg.bytes_down * 8 / ms, "lost": leg.up.dropped + leg.down.dropped})
	return {"legs": out}
