class_name Settings
extends RefCounted
## Preferenze del giocatore, salvate in JSON. Un file mancante o rovinato vale i predefiniti.

enum Response { STANDARD, LINEAR, DYNAMIC } ## Risposta della levetta destra.

var path := "user://impostazioni.json"
var mouse_sens := GameConfig.MOUSE_SENS_DEFAULT
var last_ip := ""
var show_fps := true
var sprint_bob := true
var volume := GameConfig.VOLUME_DEFAULT ## 0..1, 0 = muto.
var new_rifle := true ## Falso: il fucile d'assalto della versione 0.7, per confronto.
var fps_limited := true ## Un fotogramma per ogni aggiornamento dello schermo.
var bots := GameConfig.BOTS_DEFAULT
var bot_difficulty := BotBrain.Difficulty.NORMAL

# Schermata "Controller": i predefiniti stanno in reset_controller().
var aim_assist: AimAssist.Level
var pad_sens_x: float
var pad_sens_y: float
var pad_sens_aim: float ## Si applica in mira, oltre alla divisione per lo zoom.
var pad_curve: Response
var deadzone_left: float
var deadzone_right: float


func _init() -> void:
	reset_controller()


func reset_controller() -> void:
	aim_assist = AimAssist.Level.NORMAL
	pad_sens_x = GameConfig.PAD_SENS_DEFAULT
	pad_sens_y = GameConfig.PAD_SENS_DEFAULT
	pad_sens_aim = GameConfig.PAD_AIM_SENS_DEFAULT
	pad_curve = Response.STANDARD
	deadzone_left = GameConfig.STICK_DEADZONE
	deadzone_right = GameConfig.STICK_DEADZONE


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_bytes(path).get_string_from_utf8()) != OK or not json.data is Dictionary:
		return
	mouse_sens = _number(json.data.get("sensibilita_mouse"), mouse_sens)
	var ip: Variant = json.data.get("ultimo_ip")
	if ip is String and ip.is_valid_ip_address():
		last_ip = ip
	var fps: Variant = json.data.get("mostra_fps")
	if fps is bool:
		show_fps = fps
	var bob: Variant = json.data.get("oscillazione_corsa")
	if bob is bool:
		sprint_bob = bob
	var rifle: Variant = json.data.get("fucile_nuovo")
	if rifle is bool:
		new_rifle = rifle
	var limited: Variant = json.data.get("limite_fps")
	if limited is bool:
		fps_limited = limited
	volume = _number(json.data.get("volume"), volume, 0.0, 1.0)
	bots = roundi(_number(json.data.get("bot"), bots, 0, GameConfig.MAX_PLAYERS - 1))
	bot_difficulty = roundi(_number(json.data.get("difficolta_bot"), bot_difficulty, 0, BotBrain.Difficulty.HARD)) as BotBrain.Difficulty
	_load_controller(json.data)


## Fino alla versione 0.1 c'erano una sola sensibilità del pad e un interruttore per l'aiuto alla
## mira: valgono solo se manca la voce nuova.
func _load_controller(data: Dictionary) -> void:
	var old: Variant = data.get("aiuto_mira")
	var level: Variant = data.get("mira_assistita", AimAssist.Level.OFF if old is bool and not old else AimAssist.Level.NORMAL)
	aim_assist = roundi(_number(level, aim_assist, 0, AimAssist.Level.NORMAL)) as AimAssist.Level
	var sens: Variant = data.get("sensibilita_pad")
	pad_sens_x = _number(data.get("sensibilita_pad_orizzontale", sens), pad_sens_x)
	pad_sens_y = _number(data.get("sensibilita_pad_verticale", sens), pad_sens_y)
	pad_sens_aim = _number(data.get("sensibilita_pad_in_mira"), pad_sens_aim, GameConfig.PAD_AIM_SENS_MIN, GameConfig.PAD_AIM_SENS_MAX)
	pad_curve = roundi(_number(data.get("curva_pad"), pad_curve, 0, Response.DYNAMIC)) as Response
	deadzone_left = _number(data.get("zona_morta_sinistra"), deadzone_left, GameConfig.STICK_DEADZONE_MIN, GameConfig.STICK_DEADZONE_MAX)
	deadzone_right = _number(data.get("zona_morta_destra"), deadzone_right, GameConfig.STICK_DEADZONE_MIN, GameConfig.STICK_DEADZONE_MAX)


func save_file() -> void:
	# Scrive a parte e poi sostituisce: un'interruzione non rovina il file.
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"sensibilita_mouse": mouse_sens, "ultimo_ip": last_ip,
			"mostra_fps": show_fps, "oscillazione_corsa": sprint_bob, "volume": volume,
			"fucile_nuovo": new_rifle, "limite_fps": fps_limited,
			"bot": bots, "difficolta_bot": bot_difficulty, "mira_assistita": aim_assist,
			"sensibilita_pad_orizzontale": pad_sens_x, "sensibilita_pad_verticale": pad_sens_y,
			"sensibilita_pad_in_mira": pad_sens_aim, "curva_pad": pad_curve,
			"zona_morta_sinistra": deadzone_left, "zona_morta_destra": deadzone_right}, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, path)


## Velocità di rotazione, da 0 a 1, per una corsa della levetta da 0 a 1 già senza zona morta.
static func response(curve: Response, x: float) -> float:
	match curve:
		Response.LINEAR:
			return x
		Response.DYNAMIC:
			return 0.6 * x + 0.4 * (4.0 * pow(x - 0.5, 3.0) + 0.5)
	return x * x


## Quale fucile d'assalto si disegna. Solo qui: non passa in rete.
func apply_rifle() -> void:
	WeaponModels.old_rifle = not new_rifle


func apply_fps_limit() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if fps_limited else DisplayServer.VSYNC_DISABLED)


## Volume generale, subito: vale per ogni suono del gioco.
func apply_volume() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


static func _number(v: Variant, fallback: float, low := GameConfig.SENS_MIN, high := GameConfig.SENS_MAX) -> float:
	if (v is float or v is int) and is_finite(v):
		return clampf(v, low, high)
	return fallback
