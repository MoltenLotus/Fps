class_name Package
extends RefCounted
## Controlla l'eseguibile Windows senza Windows: estrae i dati incorporati e li fa girare
## con il motore Linux di distribuzione, da una cartella vuota, senza toccare i sorgenti.

const EXE := "res://build/windows/ProgettoFPS.exe"
const DIGEST := "res://build/ProgettoFPS.sha256" ## Scritta da build_windows.sh.
const RUNTIME := ".local/share/godot/export_templates/4.8.stable/linux_release.x86_64"
const MAGIC := 0x43504447 ## "GDPC"
## Non finiscono nel pacchetto (exclude_filter in export_presets.cfg).
const NOT_SOURCES := ["build", "docs", "tests"]


static func runtime() -> String:
	return OS.get_environment("HOME").path_join(RUNTIME)


## Sorgente modificato dopo la creazione di `exe`, il più recente; vuoto se non ce ne sono.
static func newer_source(exe: String, dir := "res://") -> String:
	var found := ""
	var newest := FileAccess.get_modified_time(exe)
	for path in _sources(dir):
		var t := FileAccess.get_modified_time(path)
		if t > newest:
			newest = t
			found = path
	return found


static func _sources(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["gd", "tscn", "tres", "svg", "png", "gdshader", "godot", "cfg"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and not d in NOT_SOURCES:
			out.append_array(_sources(dir.path_join(d)))
	return out


## Estrae in `out` i dati in coda a `exe`. Restituisce il problema trovato, vuoto se va tutto bene.
static func extract(exe: String, out: String) -> String:
	var f := FileAccess.open(exe, FileAccess.READ)
	if f == null or f.get_length() < 1024 or f.get_16() != 0x5A4D:
		return "non è un eseguibile Windows"
	# In coda: dati, loro lunghezza (8 byte), firma "GDPC".
	f.seek(f.get_length() - 12)
	var size := f.get_64()
	if f.get_32() != MAGIC or size <= 0 or size > f.get_length() - 12:
		return "dati del gioco assenti in coda all'eseguibile"
	f.seek(f.get_length() - 12 - size)
	var data := f.get_buffer(size)
	if data.decode_u32(0) != MAGIC:
		return "dati del gioco rovinati"
	var o := FileAccess.open(out, FileAccess.WRITE)
	if o == null or not o.store_buffer(data):
		return "estrazione non riuscita"
	o.close()
	return ""


## Confronta l'eseguibile con l'impronta registrata alla creazione.
static func check_digest(exe: String) -> String:
	var want := FileAccess.get_file_as_string(DIGEST).get_slice(" ", 0).strip_edges()
	if want.length() != 64:
		return "impronta assente, ricreare con ./build_windows.sh"
	return "" if FileAccess.get_sha256(exe) == want else "contenuto diverso da quello creato"


## Avvia i dati estratti con il motore Linux e prova a entrarci in partita. Vuoto se riesce.
static func play(tree: SceneTree, exe: String) -> String:
	var dir := "/tmp/pacchetto_fps_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(dir)
	var problem := extract(exe, dir + "/gioco.pck")
	if problem != "":
		OS.execute("rm", ["-rf", dir])
		return problem
	# La porta deve essere libera, o si entrerebbe nella partita di un altro programma.
	var probe := PacketPeerUDP.new()
	if probe.bind(GameConfig.PORT) != OK:
		OS.execute("rm", ["-rf", dir])
		return "porta %d occupata da un altro programma" % GameConfig.PORT
	probe.close()
	# Il motore di distribuzione ignora --main-pck: carica solo i dati accanto a sé con il suo nome.
	DirAccess.copy_absolute(runtime(), dir + "/gioco", 0b111101101)
	var pid := OS.create_process("/bin/sh", ["-c",
			'cd "$1" && XDG_DATA_HOME="$1/dati" exec ./gioco --headless -- --ospita >registro.txt 2>&1', "sh", dir])
	var c: GameClient = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and (c == null or not c.ready) and OS.is_process_running(pid):
		if c == null or c.status == GameClient.Status.ENDED:
			var net := ENetClient.new()
			net.open("127.0.0.1", GameConfig.PORT)
			c = GameClient.new(net)
		c.tick(PlayerCmd.new())
		await tree.physics_frame
	var alive := OS.is_process_running(pid)
	if c != null and c.ready:
		for i in 60:
			c.tick(PlayerCmd.make(Vector2(0, 1), 0.0, 0.0, 0))
			await tree.physics_frame
	var log_ := FileAccess.get_file_as_string(dir + "/registro.txt")
	if not alive:
		problem = "il gioco estratto si chiude da solo"
	elif not c.ready:
		problem = "non si entra nella partita ospitata dal pacchetto"
	elif c.remote_ids().size() != 1 or c.state.horizontal_speed() < 4.0:
		problem = "partita del pacchetto non funzionante"
	elif log_.contains("SCRIPT ERROR"):
		problem = "errori di script nel pacchetto"
	if c != null:
		c.leave()
	if OS.is_process_running(pid):
		OS.kill(pid)
	OS.execute("rm", ["-rf", dir])
	return problem if problem == "" else "%s\n%s" % [problem, log_.left(600)]
