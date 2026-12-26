class_name BotSkill
extends RefCounted
## Bravura dei bot come dati [REG]: una riga per difficoltà, più il carattere del singolo bot.
## `error` è tarato sulle percentuali di R27: la suite "bot" dice se va ritoccato.

const ROWS: Array[Dictionary] = [
	{"reaction": 0.60, "turn": 180.0, "error": 4.5, "lag": 0.25, "recoil": 0.4, "burst": Vector2(4, 9), "rest": 0.40, "agility": 0.6},
	{"reaction": 0.35, "turn": 300.0, "error": 2.1, "lag": 0.16, "recoil": 0.7, "burst": Vector2(5, 12), "rest": 0.25, "agility": 0.9},
	{"reaction": 0.20, "turn": 450.0, "error": 1.3, "lag": 0.10, "recoil": 0.9, "burst": Vector2(7, 16), "rest": 0.15, "agility": 1.2},
]

var reaction := 0 ## Passi dalla prima vista prima di accorgersi di un nemico.
var turn := 0.0 ## Rotazione massima, gradi al secondo.
var error := 0.0 ## Errore di mira tipico, gradi.
var lag := 0 ## Passi di ritardo nel seguire il bersaglio: chi inverte la corsa sfugge un po'.
var recoil := 0.0 ## Quota di rinculo compensata.
var burst := Vector2.ZERO ## Durata delle raffiche, in colpi.
var rest := 0.0 ## Pausa tipica tra le raffiche, secondi.
var agility := 0.0 ## Frequenza di salti, spinte e scivolate in combattimento.

# Carattere: varia da bot a bot.
var courage := 0.5 ## 0 prudente, 1 insegue sempre.
var tastes: Array[float] = [] ## Preferenza per ogni arma.


func _init(difficulty: int, rng: RandomNumberGenerator) -> void:
	for key: String in ROWS[difficulty]:
		set(key, ROWS[difficulty][key] if not key in ["reaction", "lag"] else GameConfig.ticks(ROWS[difficulty][key]))
	courage = rng.randf_range(0.3, 1.0)
	for i in WeaponDef.MAX:
		tastes.append(rng.randf_range(0.7, 1.5))
