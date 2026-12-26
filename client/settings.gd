class_name Settings
extends RefCounted
## Preferenze del giocatore, salvate in JSON. Un file mancante o rovinato vale i predefiniti.

var path := "user://impostazioni.json"
var mouse_sens := GameConfig.MOUSE_SENS_DEFAULT
var pad_sens := GameConfig.PAD_SENS_DEFAULT
var last_ip := ""
var show_fps := true
var sprint_bob := true
var volume := GameConfig.VOLUME_DEFAULT ## 0..1, 0 = muto.
var aim_assist := true
var bots := GameConfig.BOTS_DEFAULT
var bot_difficulty := BotBrain.Difficulty.NORMAL


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_bytes(path).get_string_from_utf8()) != OK or not json.data is Dictionary:
		return
	mouse_sens = _number(json.data.get("sensibilita_mouse"), mouse_sens)
	pad_sens = _number(json.data.get("sensibilita_pad"), pad_sens)
	var ip: Variant = json.data.get("ultimo_ip")
	if ip is String and ip.is_valid_ip_address():
		last_ip = ip
	var fps: Variant = json.data.get("mostra_fps")
	if fps is bool:
		show_fps = fps
	var bob: Variant = json.data.get("oscillazione_corsa")
	if bob is bool:
		sprint_bob = bob
	volume = _number(json.data.get("volume"), volume, 0.0, 1.0)
	var assist: Variant = json.data.get("aiuto_mira")
	if assist is bool:
		aim_assist = assist
	bots = roundi(_number(json.data.get("bot"), bots, 0, GameConfig.MAX_PLAYERS - 1))
	bot_difficulty = roundi(_number(json.data.get("difficolta_bot"), bot_difficulty, 0, BotBrain.Difficulty.HARD)) as BotBrain.Difficulty


func save_file() -> void:
	# Scrive a parte e poi sostituisce: un'interruzione non rovina il file.
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"sensibilita_mouse": mouse_sens, "sensibilita_pad": pad_sens, "ultimo_ip": last_ip,
			"mostra_fps": show_fps, "oscillazione_corsa": sprint_bob, "volume": volume, "aiuto_mira": aim_assist,
			"bot": bots, "difficolta_bot": bot_difficulty}, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, path)


## Volume generale, subito: vale per ogni suono del gioco.
func apply_volume() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


static func _number(v: Variant, fallback: float, low := GameConfig.SENS_MIN, high := GameConfig.SENS_MAX) -> float:
	if (v is float or v is int) and is_finite(v):
		return clampf(v, low, high)
	return fallback
