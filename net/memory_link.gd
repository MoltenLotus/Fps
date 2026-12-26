class_name MemoryLink
extends Transport
## Collegamento in memoria: giocatore locale (senza disturbi) o prove con rete simulata.
## Non apre porte: nessuno può raggiungerlo dall'esterno.

var now_ms := 0.0
var _server_side := {} ## conn -> ClientEnd
var _events: Array = []
var _next := 1


class ClientEnd:
	extends Transport
	var link: MemoryLink
	var conn := 0
	var up: NetSim
	var down: NetSim
	var bytes_up := 0
	var bytes_down := 0
	var packets_down := 0
	var _closed := false
	var _announced := false

	func poll() -> Array:
		var out: Array = []
		if not _announced:
			_announced = true
			out.append([Ev.CONNECTED, 0, PackedByteArray()])
		for d in down.pop(link.now_ms):
			out.append([Ev.DATA, 0, d])
		if _closed and down.is_empty():
			_closed = false
			out.append([Ev.CLOSED, 0, PackedByteArray()])
		return out

	func send(_conn: int, data: PackedByteArray, reliable: bool) -> void:
		bytes_up += data.size()
		up.push(link.now_ms, data, not reliable)

	func close() -> void:
		link._events.append([Ev.CLOSED, conn, PackedByteArray()])
		link._server_side.erase(conn)


func connect_client(up := NetSim.new(), down := NetSim.new()) -> ClientEnd:
	var c := ClientEnd.new()
	c.link = self
	c.conn = _next
	_next += 1
	c.up = up
	c.down = down
	_server_side[c.conn] = c
	_events.append([Ev.CONNECTED, c.conn, PackedByteArray()])
	return c


func poll() -> Array:
	var out := _events
	_events = []
	for conn: int in _server_side:
		for d in _server_side[conn].up.pop(now_ms):
			out.append([Ev.DATA, conn, d])
	return out


func send(conn: int, data: PackedByteArray, reliable: bool) -> void:
	if _server_side.has(conn):
		var c: ClientEnd = _server_side[conn]
		c.bytes_down += data.size()
		c.packets_down += 1
		c.down.push(now_ms, data, not reliable)


func drop(conn: int) -> void:
	if _server_side.has(conn):
		_server_side[conn]._closed = true
		_server_side.erase(conn)


func close() -> void:
	for conn: int in _server_side.keys():
		drop(conn)
