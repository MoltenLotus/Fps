class_name CmdLog
extends RefCounted
## Comandi registrati, 10 byte per passo: servono a ripetere una partita identica.

var data := PackedByteArray()


func add(cmd: PlayerCmd) -> void:
	var at := data.size()
	data.resize(at + PlayerCmd.BYTES)
	cmd.write(data, at)


func size() -> int:
	return data.size() / PlayerCmd.BYTES


## Oltre la fine restituisce comandi neutri.
func at(i: int) -> PlayerCmd:
	return PlayerCmd.read(data, i * PlayerCmd.BYTES) if i >= 0 and i < size() else PlayerCmd.new()


func save_to(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(data)
	return OK


static func load_from(path: String) -> CmdLog:
	var log_ := CmdLog.new()
	log_.data = FileAccess.get_file_as_bytes(path)
	log_.data.resize(log_.data.size() / PlayerCmd.BYTES * PlayerCmd.BYTES)
	return log_
