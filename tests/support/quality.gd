class_name Quality
extends RefCounted
## Prova R15 con processi separati: server, intermediario che disturba la rete, 4 client.


static func run(suite: TestSuite, secs: float, rtt: float, jitter: float, loss: float) -> Dictionary:
	var p := Procs.new(suite.tree)
	var port := Procs.free_port()
	var via := Procs.free_port()
	p.start("server", "server", ["port=%d" % port, "secs=%d" % (secs + 30), "trace=%s/server.bin" % p.dir])
	p.start("proxy", "proxy", ["port=%d" % via, "to=%d" % port, "rtt=%f" % rtt, "jitter=%f" % jitter, "loss=%f" % loss, "secs=%d" % (secs + 12)])
	await p.wait("server", "listening", 10)
	await p.wait("proxy", "listening", 10)
	for i in 4:
		p.start("c%d" % i, "client", ["port=%d" % via, "secs=%f" % (secs + 6), "move=%f" % secs, "seed=%d" % (40 + i), "trace=%s/c%d.bin" % [p.dir, i]])
	var out := {"clients": [], "states": [], "released": [], "rests": [], "remote": Stats.new(), "dir": p.dir}
	for i in 4:
		var done: Variant = await p.wait("c%d" % i, "done", secs + 40)
		out.clients.append(done)
		out.states.append(p.events("c%d" % i, "state"))
		out.released.append(p.events("c%d" % i, "released"))
		out.rests.append(p.events("c%d" % i, "rest"))
		suite.check(p.events("c%d" % i, "ended").is_empty(), "client %d mai scollegato" % i)
	out.proxy = await p.wait("proxy", "done", 30)
	out.server = await p.wait("server", "done", 40)
	out.server_rests = p.events("server", "rest")
	var errs := p.script_errors()
	suite.check(errs.is_empty(), "errori nei processi: %s" % "\n".join(errs))
	p.stop_all()
	var truth := {}
	var raw := FileAccess.get_file_as_bytes(p.dir + "/server.bin").to_float32_array()
	var by_seq := {}
	for i in range(0, raw.size() - 6, 7):
		var at := Vector3(raw[i + 2], raw[i + 3], raw[i + 4])
		truth[int(raw[i]) * 16 + int(raw[i + 1])] = at
		by_seq[int(raw[i + 5]) * 16 + int(raw[i + 1])] = [at, raw[i + 6]]
	for list: Array in out.states:
		for s: Dictionary in list:
			var same: Variant = by_seq.get(int(s.seq) * 16 + int(s.id))
			if same != null:
				s.server_diff = same[0].distance_to(Vector3(s.pos[0], s.pos[1], s.pos[2]))
				s.fuel_diff = absf(same[1] - s.fuel)
	out.stuck = _stuck_windows(raw, secs)
	for k in 4:
		raw = FileAccess.get_file_as_bytes("%s/c%d.bin" % [p.dir, k]).to_float32_array()
		for i in range(0, raw.size() - 4, 5):
			var t := floori(raw[i])
			var id := int(raw[i + 1])
			var a: Variant = truth.get(t * 16 + id)
			var b: Variant = truth.get((t + 1) * 16 + id)
			if a != null and b != null:
				out.remote.add(a.lerp(b, raw[i] - t).distance_to(Vector3(raw[i + 2], raw[i + 3], raw[i + 4])))
	return out


## Finestre di 10 s in cui un giocatore è rimasto quasi fermo: indizio di stato bloccato.
static func _stuck_windows(raw: PackedFloat32Array, secs: float) -> int:
	var boxes := {}
	var first := {}
	for i in range(0, raw.size() - 6, 7):
		var id := int(raw[i + 1])
		var start: float = first.get_or_add(id, raw[i])
		var w := int((raw[i] - start) / 600.0)
		if (w + 1) * 10 > secs:
			continue
		var pos := Vector3(raw[i + 2], raw[i + 3], raw[i + 4])
		var key := Vector2i(id, w)
		boxes[key] = boxes[key].expand(pos) if boxes.has(key) else AABB(pos, Vector3.ZERO)
	var stuck := 0
	for key: Vector2i in boxes:
		stuck += int(boxes[key].size.length() < 3.0)
	return stuck
