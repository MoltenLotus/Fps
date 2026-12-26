class_name Shot
extends RefCounted
## Un colpo partito: da qui chiunque ricava le stesse direzioni dei pallini.

var player := 0
var weapon := 0
var number := 0 ## Progressivo del giocatore.
var origin := Vector3.ZERO ## Occhi di chi spara.
var yaw := 0.0
var pitch := 0.0 ## Sguardo con il rinculo, senza dispersione.
var spread := 0.0 ## Semiangolo del cono, in gradi.
var tick := 0 ## Passo del server. Per i propri colpi predetti: numero di sequenza del comando.
var hits := 0 ## Solo per i colpi altrui: un bit per ogni pallino che ha ferito qualcuno.


## Direzione di un pallino: distribuzione uniforme nel cono, ripetibile.
func direction(pellet: int) -> Vector3:
	var h := mix(player | weapon << 8 | number << 16 | pellet << 32)
	var angle := deg_to_rad(spread) * sqrt((h & 0xFFFFFF) / float(0x1000000))
	var around := (h >> 32 & 0xFFFFFF) / float(0x1000000) * TAU
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	return (-b.z * cos(angle) + (b.x * cos(around) + b.y * sin(around)) * sin(angle)).normalized()


## Mescola i bit di un intero (splitmix64).
static func mix(x: int) -> int:
	x += -0x61C8864680B583EB
	x = (x ^ (x >> 30 & 0x3FFFFFFFF)) * -0x40A7B892E31B1A47
	x = (x ^ (x >> 27 & 0x1FFFFFFFFF)) * -0x6B2FB644ECCEEE15
	return x ^ (x >> 31 & 0x1FFFFFFFF)
