class_name PadPlayer
extends RefCounted
## Giocatore simulato imperfetto che muove solo gli assi del pad (prova di efficacia di R30).
## Vede bersaglio e mirino com'erano 0,25 s fa; da lì tiene conto a memoria di quanto ha girato
## la levetta e di dove dovrebbe andare il bersaglio. Sbaglia a valutare dove puntare e ha la mano
## incerta. Conosce sensibilità, zona morta e zoom, come chiunque abbia fatto pratica, ma non sa se
## la mira assistita è accesa: crede sempre di girare quanto ha chiesto. Gli errori dipendono solo
## dal seme.

const REACTION := 15 ## Passi.
const LOOKBACK := 6 ## Passi su cui stima la velocità.
const LEAD := 0.85 ## Quanto anticipa del movimento che non ha ancora visto.
const GAIN := 8.0 ## Fretta di correggere, 1/s.
const JUDGE := 0.3 ## Errore nel valutare dove puntare: deviazione, metri sul bersaglio...
const JUDGE_TIME := 0.35 ## ...e quanto dura.
const HAND := 0.05 ## Incertezza della mano, in corsa della levetta...
const HAND_TIME := 0.12

var _rng := RandomNumberGenerator.new()
var _seen: Array[Vector3] = [] ## Punti veri del bersaglio, dal più vecchio: legge solo quelli passati.
var _looks: Array[Vector2] = [] ## Mirino vero: anche questo si legge solo in ritardo.
var _eye := Vector3.ZERO ## I propri occhi al passo prima.
var _turns: Array[Vector2] = [] ## Rotazioni chieste nell'ultimo tempo di reazione.
var _judge := Vector2.ZERO
var _hand := Vector2.ZERO


func _init(seed_: int) -> void:
	_rng.seed = seed_


## Un passo: `chest` è il busto adesso, `look` dove punta il mirino, `top` i gradi al secondo a
## fondo corsa (orizzontale, verticale). Restituisce la levetta destra come la legge il gioco.
func stick(eye: Vector3, chest: Vector3, look: Vector2, top: Vector2, zone: float) -> Vector2:
	_judge = _wander(_judge, JUDGE, JUDGE_TIME)
	_hand = _wander(_hand, HAND, HAND_TIME)
	_seen.append(chest)
	_looks.append(look)
	if _seen.size() <= REACTION + LOOKBACK:
		return Vector2.ZERO
	if _seen.size() > REACTION + LOOKBACK + 1:
		_seen.pop_front()
		_looks.pop_front()
	var speed := (_seen[LOOKBACK] - _seen[0]) / (LOOKBACK * GameConfig.DT)
	var d := _seen[LOOKBACK] + speed * REACTION * GameConfig.DT * LEAD - eye
	var distance := d.length()
	var was := _looks[LOOKBACK]
	var error := Vector2(angle_difference(was.x, atan2(-d.x, -d.z)), atan2(d.y, Vector2(d.x, d.z).length()) - was.y)
	for turn in _turns:
		error -= turn
	error += _judge * Vector2(1.0, 0.5) / distance
	# Il proprio passo lo conosce senza ritardo.
	var own := (eye - _eye) / GameConfig.DT
	_eye = eye
	var rate := error * GAIN + Vector2((own.x - speed.x) / distance, 0.0)
	var wanted := Vector2(-rad_to_deg(rate.x) / top.x, -rad_to_deg(rate.y) / top.y)
	wanted = wanted.limit_length(1.0)
	_turns.append(Vector2(-deg_to_rad(wanted.x * top.x), -deg_to_rad(wanted.y * top.y)) * GameConfig.DT)
	if _turns.size() > REACTION:
		_turns.pop_front()
	# Al contrario della curva Standard: per una velocità v serve la radice di v.
	var push := wanted.normalized() * sqrt(wanted.length()) + _hand
	return push.normalized() * (zone + (1.0 - zone) * minf(push.length(), 1.0))


## Rumore che vaga attorno a zero con deviazione `size` e memoria `time`.
func _wander(v: Vector2, size: float, time: float) -> Vector2:
	var keep := exp(-GameConfig.DT / time)
	return v * keep + Vector2(_rng.randfn(), _rng.randfn()) * size * sqrt(1.0 - keep * keep)
