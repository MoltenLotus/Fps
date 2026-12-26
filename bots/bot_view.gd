class_name BotView
extends RefCounted
## Percezione di un bot: confine tra ciò che il server sa e ciò che il bot può sapere.
## I membri con il trattino basso sono informazioni segrete: li usa solo questa classe per
## calcolare che cosa si vede e si sente, mai i cervelli. Nulla di altrui va esposto grezzo.

const FOV_DEG := 110.0 ## Campo visivo totale, davanti allo sguardo.
const HEARING := 25.0
const HEARING_ERROR_MIN := 3.2 ## Metri; R27 chiede almeno 3.
const HEARING_ERROR_MAX := 6.0
const MEMORY := 180 ## Passi per cui si ricorda un nemico non più visto (3 s).
const LOOK_EVERY := 3 ## Ogni nemico si cerca un passo su tre: i raggi si distribuiscono nel tempo.
const LOST_AFTER := 30 ## Nascosto per più di così, il nemico va riconosciuto da capo.


## Ciò che si sa di un nemico, fermo all'ultima volta che lo si è visto.
class Contact:
	var id := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO ## Stimata tra due osservazioni.
	var low := false
	var shielded := false ## Protezione dopo la ricomparsa: si vede.
	var visible := false
	var chest := false ## Busto scoperto; altrimenti sporge solo la testa.
	var since := 0 ## Passo da cui lo si vede: da qui parte la reazione.
	var seen := 0 ## Ultima osservazione.


var tick := 0
var id := 0
var state: PlayerState ## Il proprio stato, da non modificare.
var hp := 0
var cfg: GameConfig
var world: SimWorld ## Geometria dell'arena, senza giocatori: raggi e percorsi.
var routes: ArenaRoutes:
	get:
		return _server.get_ref().routes()

var contacts := {} ## id -> Contact: nemici in vista o ricordati.
var noise := Vector3.ZERO ## Ultimo sparo sentito, posizione approssimata.
var noise_at := -100000
var hurt_from := Vector3.ZERO ## Direzione da cui è arrivato l'ultimo colpo subito.
var hurt_at := -100000
var lives := 0 ## Cambia a ogni ricomparsa.

var _server: WeakRef ## GameServer: altrimenti i riferimenti sarebbero circolari.


func _init(server: GameServer, id_: int) -> void:
	_server = weakref(server)
	id = id_
	cfg = server.cfg
	world = server.world


## Prima di think(), quando tutti i giocatori sono nella posizione del passo precedente.
func refresh(tick_: int, state_: PlayerState, hp_: int) -> void:
	tick = tick_
	state = state_
	hp = hp_
	if state.dead or state.frozen:
		contacts.clear()
		return
	var players: Dictionary = _server.get_ref().players
	for other: int in contacts.keys():
		# Le uccisioni sono annunciate a tutti: un morto non si cerca più.
		if tick - contacts[other].seen > MEMORY or not players.has(other) or players[other].state.dead:
			contacts.erase(other)
	var me: PlayerCmd = players[id].last_cmd
	var look := Basis.from_euler(Vector3(me.pitch_rad(), me.yaw_rad(), 0)) * Vector3.FORWARD
	for other: int in players:
		if other != id and (tick + id + other) % LOOK_EVERY == 0 and not players[other].state.dead:
			_look_for(players[other], look)


func visible_contacts() -> Array:
	return contacts.values().filter(func(c: Contact) -> bool: return c.visible)


func _look_for(p: GameServer.Player, look: Vector3) -> void:
	var c: Contact = contacts.get(p.id)
	var eyes := state.eyes(cfg)
	var low := p.state.low()
	var chest := p.state.pos + HitZones.chest(low, cfg)
	var head := p.state.pos + HitZones.head(low, cfg)
	var sees_chest := _in_fov(chest - eyes, look) and _clear(eyes, chest)
	if not sees_chest and not (_in_fov(head - eyes, look) and _clear(eyes, head)):
		if c != null:
			c.visible = false
		return
	if c == null:
		c = Contact.new()
		c.id = p.id
		c.since = tick
		contacts[p.id] = c
	elif tick - c.seen > LOST_AFTER:
		c.since = tick
	var moved := p.state.pos - c.pos
	var fresh := c.seen > 0 and tick - c.seen <= LOOK_EVERY * 2 and moved.length() < 2.0
	c.vel = moved / ((tick - c.seen) * GameConfig.DT) if fresh else Vector3.ZERO
	c.pos = p.state.pos
	c.low = low
	c.shielded = p.protection > 0
	c.chest = sees_chest
	c.visible = true
	c.seen = tick


static func _in_fov(to: Vector3, look: Vector3) -> bool:
	return to.normalized().dot(look) >= cos(deg_to_rad(FOV_DEG * 0.5))


func _clear(from: Vector3, to: Vector3) -> bool:
	return world.ray(from, to, SimWorld.LAYER_SOLID).is_empty()


## Ogni colpo altrui, a qualunque distanza. Chi è già in vista non aggiunge nulla.
func _on_shot(shot: Shot) -> void:
	if state == null or state.dead or shot.origin.distance_to(state.eyes(cfg)) > HEARING:
		return
	if contacts.has(shot.player) and contacts[shot.player].visible:
		return
	# L'errore resta uguale per una raffica intera: ascoltare più colpi non lo riduce.
	var h := Shot.mix(id | shot.player << 8 | (shot.tick / 90) << 16)
	var angle := (h & 0xFFFF) / 65536.0 * TAU
	var error := lerpf(HEARING_ERROR_MIN, HEARING_ERROR_MAX, (h >> 16 & 0xFFFF) / 65536.0)
	noise = shot.origin + Vector3(cos(angle), 0, sin(angle)) * error
	noise_at = tick


## Danno subito: `from` sono gli occhi di chi ha sparato, il bot ne sa solo la direzione.
func _on_damage(from: Vector3, _amount: int) -> void:
	if state == null:
		return
	hurt_from = (from - state.eyes(cfg)).normalized()
	hurt_at = tick


## Appena ricomparso: i ricordi non valgono più.
func _on_respawn() -> void:
	contacts.clear()
	noise_at = -100000
	hurt_at = -100000
	lives += 1
