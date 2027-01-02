class_name GameConfig
extends RefCounted
## Valori regolabili [REG]; quelli delle singole armi stanno accanto, in weapons.gd.
## Il primo gruppo (SYNCED) viene imposto dal server ai client all'ingresso.

# --- Corpo ---
var radius := 0.4
var stand_height := 1.8
var crouch_height := 1.0
var stand_eye := 1.65
var crouch_eye := 0.85
var step_height := 0.35
var max_slope_deg := 45.0

# --- Corsa ---
var run_speed := 5.0
var sprint_speed := 7.5
var crouch_speed := 2.5
var ground_accel := 40.0
var sprint_angle_deg := 45.0
var max_horizontal_speed := 12.0
var max_fall_speed := 40.0

# --- Salto e aria ---
var gravity := 20.0
var jump_speed := 6.93
var coyote_time := 0.1
var jump_buffer_time := 0.1
var air_accel := 15.0
var air_speed := 7.5

# --- Scivolata ---
var slide_min_speed := 6.5
var slide_start_speed := 10.0
var slide_end_speed := 5.0
var slide_time := 0.4
var slide_cooldown := 0.5
var slide_buffer_time := 0.75 ## Validità di un tocco in volo, fino all'atterraggio.
var slide_land_time := 0.1 ## Pressione ancora valida dopo l'atterraggio.

# --- Jetpack (carburante 0..1) ---
var jet_burn_time := 1.0
var jet_target_speed := 4.0
var jet_accel := 10.0
var jet_ignition_cost := 0.1
var jet_recharge_delay := 0.4
var jet_recharge_time := 2.0

# --- Corsa sui muri ---
var wall_min_height := 0.5
var wall_min_speed := 4.0
var wall_max_tilt_deg := 10.0
var wall_speed := 8.0
var wall_time := 1.5
var wall_level_time := 1.0
var wall_slip_accel := 4.0
var wall_max_runs := 3
var wall_reach := 0.25
var wall_jump_up := 6.0
var wall_jump_out := 5.0
var wall_coyote_time := 0.1

# --- Scavalcare e arrampicarsi ---
var climb_push := 0.5 ## Spinta minima verso la parete, da 0 a 1.
var climb_angle_deg := 45.0 ## Della spinta, dalla perpendicolare alla parete.
var climb_height := 1.9 ## Da terra, sopra i piedi; il minimo è step_height.
var climb_reach := 0.3 ## Distanza massima da fermi, poi in proporzione fino a...
var climb_reach_fast := 0.9 ## ...questa, a velocità di sprint.
var climb_air_min := 0.05
var climb_air_height := 0.75 ## In volo: con climb_fall_speed protegge i divieti dell'arena (R36).
var climb_air_reach := 0.25
var climb_fall_speed := 6.0 ## Cadendo più in fretta non ci si aggrappa.
var climb_jet_speed := 2.0 ## Salendo più in fretta con il jetpack, nemmeno.
var climb_depth := 0.3 ## Spessore minimo per stare in piedi sopra.
var climb_time := 0.3 ## Fino a climb_air_height, poi in proporzione fino a...
var climb_time_high := 0.5 ## ...questo, a climb_height.
var climb_out_speed := 3.0
var climb_impact_time := 0.2 ## Per quanto vale ancora la velocità persa nell'urto.
var vault_height := 1.1
var vault_depth := 0.6
var vault_drop := 2.0 ## Quanto può stare in basso il suolo dall'altra parte.
var vault_time := 0.4 ## Da fermi, poi in proporzione fino a...
var vault_time_fast := 0.35 ## ...questo, a velocità di sprint.
var vault_keep := 0.9 ## Parte della velocità conservata.

# --- Armi: regole comuni (i valori di ogni arma sono in weapons.gd) ---
var weapons: Array[WeaponDef] = WeaponDef.table()
var aim_speed := 3.5
var sprint_resume_time := 0.2 ## Dopo sparo e mira, prima che lo sprint riprenda da solo.
var fire_buffer_time := 0.1 ## Pressione ancora valida se l'arma non è pronta.
var recoil_delay := 0.12 ## Dall'ultimo colpo all'inizio del ritorno.

# --- Zone colpibili: altezze dai piedi, in piedi e da abbassati o in scivolata ---
var body_radius := 0.32
var body_top := 1.45
var body_top_low := 0.66
var head_radius := 0.17
var head_center := 1.62
var head_center_low := 0.83

# --- Vita e partita ---
var kill_height := -10.0
var max_hp := 100
var regen_delay := 4.0
var regen_rate := 60.0
var respawn_time := 3.0
var spawn_protection := 1.5
var spawn_enemy_distance := 10.0
var kills_to_win := 20
var match_time := 600.0
var over_time := 10.0 ## Classifica finale.

const SYNCED: Array[StringName] = [
	&"radius", &"stand_height", &"crouch_height", &"stand_eye", &"crouch_eye", &"step_height",
	&"max_slope_deg", &"run_speed", &"sprint_speed", &"crouch_speed", &"ground_accel",
	&"sprint_angle_deg", &"max_horizontal_speed", &"max_fall_speed", &"gravity", &"jump_speed",
	&"coyote_time", &"jump_buffer_time", &"air_accel", &"air_speed", &"slide_min_speed",
	&"slide_start_speed", &"slide_end_speed", &"slide_time", &"slide_cooldown",
	&"slide_buffer_time", &"slide_land_time", &"jet_burn_time",
	&"jet_target_speed", &"jet_accel", &"jet_ignition_cost", &"jet_recharge_delay",
	&"jet_recharge_time", &"wall_min_height", &"wall_min_speed", &"wall_max_tilt_deg",
	&"wall_speed", &"wall_time", &"wall_level_time", &"wall_slip_accel", &"wall_max_runs",
	&"wall_reach", &"wall_jump_up", &"wall_jump_out", &"wall_coyote_time",
	&"climb_push", &"climb_angle_deg", &"climb_height", &"climb_reach", &"climb_reach_fast",
	&"climb_air_min", &"climb_air_height", &"climb_air_reach", &"climb_fall_speed",
	&"climb_jet_speed", &"climb_depth", &"climb_time", &"climb_time_high", &"climb_out_speed",
	&"climb_impact_time", &"vault_height", &"vault_depth", &"vault_drop", &"vault_time",
	&"vault_time_fast", &"vault_keep", &"kill_height",
	&"aim_speed", &"sprint_resume_time", &"fire_buffer_time", &"recoil_delay", &"body_radius",
	&"body_top", &"body_top_low", &"head_radius", &"head_center", &"head_center_low", &"max_hp",
	&"regen_delay", &"regen_rate", &"respawn_time", &"spawn_protection", &"spawn_enemy_distance",
	&"kills_to_win", &"match_time", &"over_time",
]

# --- Rete ---
const TICK_RATE := 60
const DT := 1.0 / TICK_RATE
const SNAPSHOT_EVERY := 2 ## Passi tra due aggiornamenti: 30 al secondo.
const PORT := 24567
const MAX_PLAYERS := 8
const CONNECT_TIMEOUT := 4.5
const HANDSHAKE_TIMEOUT := 3.0
const LOST_TIMEOUT := 4.5 ## Silenzio dopo il quale l'altra parte è considerata caduta.
const CMD_REDUNDANCY := 8
const CMD_BUFFER := 2 ## Comandi tenuti in coda dal server contro la variazione di latenza.
const CMD_BUFFER_MAX := 12
const CMD_LAG_MAX := 15 ## Ritardo massimo del tempo di un giocatore (250 ms): oltre, comandi rilasciati.
const CATCHUP_EVERY := 10 ## Il client recupera il tempo perso con un passo in più ogni 10 al massimo.
const CATCHUP_AFTER := 0.5 ## Durata minima del ritardo prima di recuperarlo: un blocco breve della rete si risolve da sé.
const INTERP_DELAY := 0.1
const REWIND_MAX := 0.3 ## Compensazione massima della latenza.
const FLOOD_WINDOW := 0.5
const FLOOD_PACKETS_PER_WINDOW := 45 ## 1,5 volte il ritmo normale.
const FLOOD_INVALID_PER_WINDOW := 5
const FLOOD_WINDOWS_TO_KICK := 4 ## 2 s di abuso continuo.

# --- Visuale e comandi locali ---
const PITCH_LIMIT_DEG := 89.0
const FOV_HORIZONTAL_16_9 := 100.0
const WALL_TILT_DEG := 10.0
const WALL_TILT_TIME := 0.2
const BOB_MIN_SPEED := 5.5 ## Oscillazione in sprint: ampiezze dal centro, appena percepibili.
const BOB_VERTICAL := 0.012
const BOB_LATERAL := 0.006
const BOB_ROLL_DEG := 0.2
const BOB_RATE := 2.5 ## Oscillazioni verticali al secondo; laterale e inclinazione a metà ritmo.
const BOB_IN_TIME := 0.25
const BOB_OUT_TIME := 0.2
const STICK_DEADZONE := 0.15 ## Predefinita per entrambe le levette; si regola da "Controller".
const STICK_DEADZONE_MIN := 0.02
const STICK_DEADZONE_MAX := 0.5
const TRIGGER_ON := 0.35 ## Grilletti: soglie diverse, così una tirata vale una pressione sola.
const TRIGGER_OFF := 0.25
const STICK_SIDE_DEG := 81.0 ## Oltre questo angolo dall'avanti la levetta conta come tutta di lato.
const STICK_BACK_DEG := 115.0 ## Oltre questo angolo dall'avanti la levetta va indietro: sprint spento subito.
const PAD_SPRINT_GRACE := 0.25 ## Tempo massimo con la levetta non in avanti prima di perdere lo sprint.
const L3_BUFFER_TIME := 0.25 ## Validità di L3 premuto prima di spingere la levetta in avanti.
const MOUSE_DEG_PER_PIXEL := 0.022
const PAD_DEG_PER_SECOND := 90.0
const PAD_VERTICAL := 0.7 ## Velocità verticale rispetto a quella orizzontale.
const SENS_MIN := 0.1
const SENS_MAX := 10.0
const MOUSE_SENS_DEFAULT := 3.0
const PAD_SENS_DEFAULT := 2.0
const PAD_AIM_SENS_DEFAULT := 1.0
const PAD_AIM_SENS_MIN := 0.1
const PAD_AIM_SENS_MAX := 2.0
const VOLUME_DEFAULT := 0.8
const BOTS_DEFAULT := 3

# --- Mira assistita, solo pad. Angoli in gradi; gli elenchi seguono AimAssist.Level: spenta, leggera, normale ---
const ASSIST_RANGE := 40.0 ## Si moltiplica per lo zoom.
const ASSIST_RANGE_MAX := 100.0
const ASSIST_HALF_WIDTH := 0.32 ## Metri: entro questa distanza dall'asse del corpo l'effetto è pieno.
const ASSIST_EDGE_HIP := 2.5 ## Bordo della zona, in semilarghezze apparenti.
const ASSIST_EDGE_HIP_MIN := 2.5
const ASSIST_EDGE_HIP_MAX := 10.0
const ASSIST_EDGE_AIM := 1.8
const ASSIST_EDGE_AIM_MIN := 2.0 ## Si divide per lo zoom.
const ASSIST_EDGE_AIM_MAX := 8.0
const ASSIST_SLOW_HIP: Array[float] = [1.0, 0.6, 0.35] ## Velocità rimasta alla levetta destra.
const ASSIST_SLOW_AIM: Array[float] = [1.0, 0.65, 0.35]
const ASSIST_FOLLOW_HIP: Array[float] = [0.0, 0.45, 0.7] ## Parte dello spostamento del bersaglio seguita con la sola levetta destra.
const ASSIST_FOLLOW_AIM: Array[float] = [0.0, 0.4, 0.7]
const ASSIST_FOLLOW_MAX: Array[float] = [0.0, 40.0, 75.0] ## Gradi al secondo.
## Aggancio: agisce spostandosi con la levetta sinistra, allo stesso modo con e senza L2.
const ASSIST_LOCK_EDGE: Array[float] = [0.0, 3.0, 4.5] ## Bordo della zona, in semilarghezze apparenti.
const ASSIST_LOCK_EDGE_MIN: Array[float] = [0.0, 3.5, 5.0]
const ASSIST_LOCK_EDGE_MAX: Array[float] = [0.0, 10.0, 14.0]
const ASSIST_LOCK_ZOOM := 1.3 ## Oltre questo zoom la zona si restringe in proporzione.
const ASSIST_LOCK_FOLLOW: Array[float] = [0.0, 0.65, 0.85]
const ASSIST_LOCK_FOLLOW_MAX: Array[float] = [0.0, 90.0, 160.0]
const ASSIST_LOCK_SPEED: Array[float] = [0.0, 2.5, 3.0] ## Correzione verso il corpo: gradi al secondo per grado di distanza...
const ASSIST_LOCK_SPEED_MAX: Array[float] = [0.0, 12.0, 20.0] ## ...e al massimo.
const ASSIST_LOCK_FREE := 0.5 ## Semilarghezze attorno all'asse in cui non corregge.
const ASSIST_LOCK_FORWARD := 0.4 ## Correzione rimasta andando solo avanti o indietro; lì il proprio moto non si segue affatto.
const ASSIST_LOCK_SHARED := 0.3 ## Corsa della levetta destra da cui l'aggancio lascia tutto lo spazio alla mano...
const ASSIST_LOCK_SHARED_FIX := 0.5 ## ...con questa parte della correzione.
const ASSIST_LOCK_CEDE_FROM := 0.05 ## Corsa della levetta destra da cui l'aggancio contrario a lei comincia a cedere...
const ASSIST_LOCK_CEDE_FULL := 0.18 ## ...e da cui non si oppone più.
const ASSIST_LOCK_HOLD := 0.15 ## Secondi in cui si spegne lasciando la levetta: cambiando verso resta attivo.
const ASSIST_TURN_MAX := 2.0 ## Quante volte quel limite può girare la visuale in orizzontale, guardando in alto o in basso.
const ASSIST_STEEP_FROM := 60.0 ## Pendenza dello sguardo o del bersaglio da cui inseguimento, correzione e richiamo calano...
const ASSIST_STEEP_FULL := 75.0 ## ...e da cui non agiscono.
const ASSIST_PULL_TIME := 0.15 ## Richiamo premendo L2, solo nel livello normale.
const ASSIST_PULL_SPEED := 45.0
const ASSIST_PULL_PART := 0.7 ## Parte massima della distanza iniziale.
const ASSIST_PULL_EVERY := 0.5
const ASSIST_YIELD_FROM := 0.75 ## Corsa della levetta destra da cui l'aiuto comincia a cedere...
const ASSIST_YIELD_FULL := 0.9 ## ...e da cui non si oppone più.
const ASSIST_YIELD_SLOW := 0.7
const ASSIST_SWITCH_RATIO := 0.6 ## Un altro bersaglio deve essere così più vicino al mirino...
const ASSIST_SWITCH_TIME := 0.1 ## ...per questo tempo; poi l'effetto rientra in altrettanto.
const ASSIST_PAD_RETURN := 0.5 ## Secondi senza mouse e tastiera prima che il pad la riaccenda.
const ASSIST_PAD_STICK := 0.25 ## Inclinazione minima perché una levetta la riaccenda.
const ASSIST_MOUSE_PIXELS := 12.0 ## Movimento voluto del mouse: spostamento netto minimo...
const ASSIST_MOUSE_TIME := 0.15 ## ...entro questo tempo.


## Porta subito i valori alla precisione con cui viaggiano in rete: così server,
## client e prove calcolano con numeri identici.
func _init() -> void:
	apply_floats(to_floats())


static func ticks(seconds: float) -> int:
	return roundi(seconds * TICK_RATE)


func to_floats() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for key in SYNCED:
		out.append(float(get(key)))
	return out


## Applica i valori ricevuti dal server. Rifiuta valori non finiti o fuori scala.
func apply_floats(values: PackedFloat32Array) -> bool:
	if values.size() != SYNCED.size():
		return false
	for v in values:
		if not is_finite(v) or absf(v) > 1000.0:
			return false
	for i in SYNCED.size():
		if typeof(get(SYNCED[i])) == TYPE_INT:
			set(SYNCED[i], int(values[i]))
		else:
			set(SYNCED[i], values[i])
	return radius > 0.05 and crouch_height >= radius * 2.0 and stand_height >= crouch_height \
			and jet_burn_time > 0.01 and jet_recharge_time > 0.01 and slide_time > 0.01 \
			and climb_time > 0.05 and climb_time_high > 0.05 and climb_time_high < 4.0 and climb_time < 4.0 \
			and vault_time > 0.05 and vault_time_fast > 0.05 and vault_time < 4.0 and vault_time_fast < 4.0 \
			and climb_impact_time >= 0.0 and climb_impact_time < 4.0 and climb_push > 0.0 \
			and aim_speed > 0.0 and sprint_resume_time >= 0.0 and sprint_resume_time < 4.0 \
			and fire_buffer_time >= 0.0 and fire_buffer_time < 4.0 and recoil_delay >= 0.0 and recoil_delay < 4.0 \
			and body_radius > 0.0 and head_radius > 0.0 and max_hp >= 1 and max_hp <= 255 \
			and respawn_time >= 0.0 and spawn_protection >= 0.0 and kills_to_win >= 1 and match_time > 0.0
