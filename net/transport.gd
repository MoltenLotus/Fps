class_name Transport
extends RefCounted
## Canale di messaggi. Il server ne tiene più d'uno (locale e di rete); il client uno solo.

enum Ev { CONNECTED, DATA, CLOSED }


## Eventi arrivati: array di [Ev, id connessione, byte].
func poll() -> Array:
	return []


func send(_conn: int, _data: PackedByteArray, _reliable: bool) -> void:
	pass


## Chiude una connessione dopo aver consegnato i messaggi affidabili in coda.
func drop(_conn: int) -> void:
	pass


## Chiude tutto avvisando subito le altre parti.
func close() -> void:
	pass
