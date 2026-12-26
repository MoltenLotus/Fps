class_name BotView
extends RefCounted
## Percezione di un bot: confine tra ciò che il server sa e ciò che il bot può sapere.
## I membri con il trattino basso sono informazioni segrete: li usa solo questa classe per
## calcolare che cosa si vede e si sente, mai BotBrain. Nulla di altrui va esposto grezzo.

var tick := 0
var id := 0
var state: PlayerState ## Il proprio stato, da non modificare.
var hp := 0
var cfg: GameConfig
var world: SimWorld ## Geometria dell'arena, senza giocatori: raggi e percorsi.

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


## Ogni colpo altrui, a qualunque distanza: qui va deciso se si sente e con quale errore.
func _on_shot(_shot: Shot) -> void:
	pass


## Danno subito: `from` sono gli occhi di chi ha sparato, il bot può saperne solo la direzione.
func _on_damage(_from: Vector3, _amount: int) -> void:
	pass


## Appena ricomparso: i ricordi non valgono più.
func _on_respawn() -> void:
	pass
